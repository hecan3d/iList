#import "SearchViewController.h"
#import "Theme.h"
#import "Cells.h"
#import "Artwork.h"
#import "InnerTube.h"
#import "Player.h"
#import "Stats.h"
#import "TrackMenu.h"
#import "PlaylistViewController.h"
#import "ArtistViewController.h"
#import "Localization.h"

typedef NS_ENUM(NSInteger, ILSearchMode) {
    ILSearchModeIdle = 0,
    ILSearchModeHistory,
    ILSearchModeSuggestions,
    ILSearchModeLoading,
    ILSearchModeResults,
    ILSearchModeError
};

@interface ILSearchCardCell : UITableViewCell
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, copy) NSString *currentURLString;
- (void)configureWithItem:(ILHomeItem *)item;
@end

@implementation ILSearchCardCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        _coverView = [[UIImageView alloc] init];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.clipsToBounds = YES;
        _coverView.backgroundColor = [ILTheme placeholderBackgroundColor];
        [self.contentView addSubview:_coverView];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [ILTheme semiboldFont:17];
        _titleLabel.textColor = [ILTheme textColor];
        [self.contentView addSubview:_titleLabel];
        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [ILTheme regularFont:13];
        _subtitleLabel.textColor = [ILTheme secondaryText];
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_subtitleLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, h = self.contentView.bounds.size.height;
    _coverView.frame = CGRectMake(16, (h - 56) / 2.0, 56, 56);
    CGFloat tx = 16 + 56 + 12;
    _titleLabel.frame = CGRectMake(tx, h / 2.0 - 22, w - tx - 20, 22);
    _subtitleLabel.frame = CGRectMake(tx, h / 2.0 + 2, w - tx - 20, 18);
}

- (void)configureWithItem:(ILHomeItem *)item {
    self.backgroundColor = [ILTheme cellBackground];
    self.titleLabel.textColor = [ILTheme textColor];
    self.titleLabel.text = item.title;
    self.subtitleLabel.text = item.subtitle;
    BOOL artist = [item.kind isEqualToString:@"artist"] || [item.browseId hasPrefix:@"UC"];
    self.coverView.layer.cornerRadius = artist ? 28 : 4;
    NSString *urlStr = item.coverURLString ?: @"";
    if (urlStr.length == 0 && item.videoId.length == 11) urlStr = [ILArtwork thumbForVideoId:item.videoId];
    self.currentURLString = urlStr;
    if (urlStr.length == 0) {
        self.coverView.image = artist ? [ILArtwork likedPlaceholder] : [ILArtwork placeholderArtwork];
        return;
    }
    self.coverView.image = [ILArtwork placeholderArtwork];
    NSString *key = urlStr;
    __weak ILSearchCardCell *weak = self;
    [ILArtwork imageForURLString:key completion:^(UIImage *image) {
        if (image && [weak.currentURLString isEqualToString:key]) weak.coverView.image = image;
    }];
}

@end

@interface SearchViewController () <UISearchResultsUpdating, UISearchBarDelegate>
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, strong) NSArray<ILTrack *> *tracks;        // результаты: песни
@property (nonatomic, strong) NSArray<ILHomeItem *> *cards;      // результаты: плейлисты/альбомы/исполнители
@property (nonatomic, strong) NSArray<NSString *> *suggestions;
@property (nonatomic, strong) NSArray<NSString *> *history;
@property (nonatomic, strong) NSTimer *debounce;
@property (nonatomic, assign) NSUInteger searchSeq;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, assign) BOOL showingSuggestions;
@property (nonatomic, assign) BOOL suppressNextUpdate;
@property (nonatomic, copy) NSString *bgErrorText;
@property (nonatomic, copy) NSString *query;
@property (nonatomic, assign) NSInteger filter; // 0 песни, 1 плейлисты, 2 альбомы, 3 исполнители
@property (nonatomic, strong) UIView *filterHeader;
@property (nonatomic, strong) NSMutableArray<UIButton *> *filterButtons;
@property (nonatomic, strong) UIView *bgView;
@property (nonatomic, strong) UILabel *bgLabel;
@property (nonatomic, strong) UIActivityIndicatorView *bgSpinner;
@end

@implementation SearchViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = ILTR(@"Поиск");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.definesPresentationContext = YES;
    self.tableView.backgroundColor = [ILTheme background];
    self.tableView.separatorColor = [ILTheme separatorColor];
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 76, 0, 0);
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.tableFooterView = [[UIView alloc] init];
    [self.tableView registerClass:[ILTrackCell class] forCellReuseIdentifier:@"TrackCell"];
    [self.tableView registerClass:[ILSearchCardCell class] forCellReuseIdentifier:@"CardCell"];
    [self.tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"SimpleCell"];

    self.tracks = @[];
    self.cards = @[];
    self.suggestions = @[];
    self.history = @[];
    self.query = @"";
    self.filterButtons = [NSMutableArray array];

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.dimsBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = ILTR(@"Артисты, песни, альбомы");
    self.searchController.searchBar.tintColor = [ILTheme accentColor];
    self.searchController.searchBar.delegate = self;
    if (@available(iOS 11.0, *)) {
        self.navigationItem.searchController = self.searchController;
        self.navigationItem.hidesSearchBarWhenScrolling = NO;
    }

    [self buildBackgroundView];
    [self reloadHistory];
    [self updateBackground];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadHistory];
    if ([self mode] == ILSearchModeHistory || [self mode] == ILSearchModeIdle) {
        [self.tableView reloadData];
        [self updateBackground];
    }
}

- (void)reloadHistory {
    self.history = [[ILStats shared] searchHistory] ?: @[];
}

- (NSString *)trimmedText {
    return [(self.searchController.searchBar.text ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

#pragma mark - Background

- (void)buildBackgroundView {
    self.bgView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 220)];
    self.bgLabel = [[UILabel alloc] init];
    self.bgLabel.numberOfLines = 0;
    self.bgLabel.textAlignment = NSTextAlignmentCenter;
    self.bgLabel.font = [ILTheme regularFont:15];
    self.bgLabel.textColor = [ILTheme secondaryText];
    [self.bgView addSubview:self.bgLabel];
    self.bgSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    self.bgSpinner.hidesWhenStopped = YES;
    [self.bgView addSubview:self.bgSpinner];
}

- (void)layoutBackground {
    CGSize size = self.tableView.bounds.size;
    if (size.width < 10) size.width = 320;
    if (size.height < 10) size.height = 300;
    self.bgView.frame = CGRectMake(0, 0, size.width, size.height);
    self.bgSpinner.center = CGPointMake(size.width / 2.0, size.height / 2.0 - 34);
    self.bgLabel.frame = CGRectMake(28, size.height / 2.0 - 8, size.width - 56, 90);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutBackground];
}

- (ILSearchMode)mode {
    if (self.loading) return ILSearchModeLoading;
    if (self.query.length > 0) return ILSearchModeResults;
    if (self.showingSuggestions) return ILSearchModeSuggestions;
    if (self.history.count > 0) return ILSearchModeHistory;
    return ILSearchModeIdle;
}

- (NSArray<ILHomeItem *> *)cardsForFilter {
    if (self.filter <= 0) return @[];
    NSString *kind = @[@"", @"playlist", @"album", @"artist"][self.filter];
    NSMutableArray *out = [NSMutableArray array];
    for (ILHomeItem *it in self.cards) {
        if ([it.kind isEqualToString:kind]) [out addObject:it];
    }
    return out;
}

- (void)updateBackground {
    ILSearchMode m = [self mode];
    BOOL hasRows = NO;
    if (m == ILSearchModeSuggestions) hasRows = self.suggestions.count > 0;
    else if (m == ILSearchModeHistory) hasRows = self.history.count > 0;
    else if (m == ILSearchModeResults) hasRows = (self.filter == 0 ? self.tracks.count : [self cardsForFilter].count) > 0;
    if (hasRows) {
        self.tableView.backgroundView = nil;
        return;
    }
    if (m == ILSearchModeSuggestions) {
        self.tableView.backgroundView = nil;
        return;
    }
    [self layoutBackground];
    self.tableView.backgroundView = self.bgView;
    if (m == ILSearchModeLoading) {
        [self.bgSpinner startAnimating];
        self.bgLabel.text = ILTR(@"Поиск…");
    } else if (m == ILSearchModeResults) {
        [self.bgSpinner stopAnimating];
        self.bgLabel.text = self.bgErrorText.length ? self.bgErrorText : ILTR(@"Ничего не найдено\nПопробуйте изменить запрос или другой фильтр.");
    } else {
        [self.bgSpinner stopAnimating];
        self.bgLabel.text = ILTR(@"Найдите свою музыку\nПоиск по каталогу YouTube Music");
    }
}

#pragma mark - Filter chips

- (void)rebuildFilterHeader {
    if (self.query.length == 0) {
        self.filterHeader = nil;
        self.tableView.tableHeaderView = nil;
        return;
    }
    NSArray<NSString *> *titles = @[ILTR(@"Песни"), ILTR(@"Плейлисты"), ILTR(@"Альбомы"), ILTR(@"Исполнители")];
    CGFloat w = self.tableView.bounds.size.width;
    if (w < 10) w = 414;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 50)];
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 2, w, 44)];
    scroll.showsHorizontalScrollIndicator = NO;
    scroll.alwaysBounceHorizontal = YES;
    scroll.scrollsToTop = NO;
    [self.filterButtons removeAllObjects];
    UIFont *font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    CGFloat x = 16;
    for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
        CGSize ts = [titles[i] sizeWithAttributes:@{NSFontAttributeName: font}];
        CGFloat bw = ceil(ts.width) + 32;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(x, 5, bw, 34);
        b.layer.cornerRadius = 17;
        b.titleLabel.font = font;
        [b setTitle:titles[i] forState:UIControlStateNormal];
        b.tag = i;
        [b addTarget:self action:@selector(onFilterTap:) forControlEvents:UIControlEventTouchUpInside];
        [scroll addSubview:b];
        [self.filterButtons addObject:b];
        x += bw + 8;
    }
    scroll.contentSize = CGSizeMake(x + 8, 44);
    [header addSubview:scroll];
    self.filterHeader = header;
    self.tableView.tableHeaderView = header;
    [self styleFilterChips];
}

- (void)styleFilterChips {
    for (NSInteger i = 0; i < (NSInteger)self.filterButtons.count; i++) {
        UIButton *b = self.filterButtons[i];
        if (i == self.filter) {
            b.backgroundColor = [ILTheme accentColor];
            [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        } else {
            b.backgroundColor = [ILTheme chipBackgroundColor];
            [b setTitleColor:[ILTheme textColor] forState:UIControlStateNormal];
        }
    }
}

- (void)onFilterTap:(UIButton *)b {
    self.filter = b.tag;
    [self styleFilterChips];
    [self.tableView reloadData];
    [self updateBackground];
    if (self.tracks.count + self.cards.count > 0) {
        [self.tableView scrollRectToVisible:CGRectMake(0, 0, 1, 1) animated:YES];
    }
}

#pragma mark - Search

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    if (self.suppressNextUpdate) { self.suppressNextUpdate = NO; return; }
    NSString *text = searchController.searchBar.text ?: @"";
    [self.debounce invalidate];
    self.debounce = nil;
    NSString *trim = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trim.length == 0) {
        self.searchSeq++;
        self.loading = NO;
        self.query = @"";
        self.showingSuggestions = NO;
        self.suggestions = @[];
        self.tracks = @[];
        self.cards = @[];
        [self reloadHistory];
        [self rebuildFilterHeader];
        [self.tableView reloadData];
        [self updateBackground];
        return;
    }
    // Пользователь печатает — показываем подсказки, результаты прячем до Return/выбора
    self.searchSeq++;
    self.loading = NO;
    self.query = @"";
    self.showingSuggestions = YES;
    self.suggestions = @[];
    [self rebuildFilterHeader];
    [self.tableView reloadData];
    [self updateBackground];
    self.debounce = [NSTimer scheduledTimerWithTimeInterval:0.22 target:self selector:@selector(fireSuggestions:) userInfo:trim repeats:NO];
}

- (void)fireSuggestions:(NSTimer *)timer {
    NSString *q = timer.userInfo;
    if (![q isEqualToString:[self trimmedText]]) return;
    NSUInteger seq = self.searchSeq;
    __weak SearchViewController *weak = self;
    [[ILInnerTube shared] suggestionsForQuery:q completion:^(NSArray<NSString *> *items) {
        SearchViewController *s = weak;
        if (!s || seq != s.searchSeq) return;
        if (![q isEqualToString:[s trimmedText]]) return;
        s.suggestions = items ?: @[];
        s.showingSuggestions = YES;
        [s.tableView reloadData];
        [s updateBackground];
    }];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [self performSearch:searchBar.text];
}

- (void)searchBarCancelButtonClicked:(UISearchBar *)searchBar {
    [self.searchController.searchBar resignFirstResponder];
}

- (void)performSearch:(NSString *)raw {
    NSString *q = [(raw ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length == 0) return;
    [self.debounce invalidate];
    self.debounce = nil;
    self.searchSeq++;
    NSUInteger seq = self.searchSeq;
    self.query = q;
    self.showingSuggestions = NO;
    self.suggestions = @[];
    self.loading = YES;
    self.tracks = @[];
    self.cards = @[];
    self.filter = 0;
    [[ILStats shared] addSearchQuery:q];
    [self reloadHistory];
    [self rebuildFilterHeader];
    [self.tableView reloadData];
    [self updateBackground];
    [self.searchController.searchBar resignFirstResponder];
    __weak SearchViewController *weak = self;
    [[ILInnerTube shared] searchAll:q completion:^(NSArray<ILTrack *> *tracks, NSArray<ILHomeItem *> *cards, NSError *error) {
        SearchViewController *s = weak;
        if (!s || seq != s.searchSeq) return;
        s.loading = NO;
        if (error) {
            s.tracks = @[];
            s.cards = @[];
            s.bgErrorText = [s friendlyError:error];
        } else {
            s.bgErrorText = nil;
            s.tracks = tracks ?: @[];
            s.cards = cards ?: @[];
        }
        [s rebuildFilterHeader];
        [s.tableView reloadData];
        [s updateBackground];
    }];
}

- (NSString *)friendlyError:(NSError *)error {
    if ([error.domain isEqualToString:NSURLErrorDomain]) return ILTR(@"Нет подключения к сети.\nПроверьте интернет и попробуйте ещё раз.");
    return error.localizedDescription ?: ILTR(@"Ошибка загрузки.");
}

- (void)runQueryFromUI:(NSString *)q {
    self.suppressNextUpdate = YES;
    self.searchController.searchBar.text = q;
    self.suppressNextUpdate = NO;
    [self performSearch:q];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    ILSearchMode m = [self mode];
    if (m == ILSearchModeSuggestions) return (NSInteger)self.suggestions.count;
    if (m == ILSearchModeHistory) return (NSInteger)self.history.count + 1; // + Очистить историю
    if (m == ILSearchModeResults) {
        if (self.filter == 0) return (NSInteger)self.tracks.count;
        return (NSInteger)[self cardsForFilter].count;
    }
    return 0;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    ILSearchMode m = [self mode];
    if (m == ILSearchModeSuggestions) return ILTR(@"Подсказки");
    if (m == ILSearchModeHistory) return ILTR(@"История поиска");
    return nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    ILSearchMode m = [self mode];
    if (m == ILSearchModeResults) {
        if (self.filter == 0) return 64;
        return 70;
    }
    return 52;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    ILSearchMode m = [self mode];
    if (m == ILSearchModeSuggestions) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SimpleCell" forIndexPath:indexPath];
        cell.backgroundColor = [ILTheme cellBackground];
        cell.textLabel.text = self.suggestions[indexPath.row];
        cell.textLabel.font = [ILTheme regularFont:16];
        cell.textLabel.textColor = [ILTheme textColor];
        cell.textLabel.textAlignment = NSTextAlignmentLeft;
        cell.imageView.image = [ILTheme icon:@"search" size:18];
        cell.imageView.tintColor = [ILTheme secondaryText];
        return cell;
    }
    if (m == ILSearchModeHistory) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"SimpleCell" forIndexPath:indexPath];
        cell.backgroundColor = [ILTheme cellBackground];
        if (indexPath.row < (NSInteger)self.history.count) {
            cell.textLabel.text = self.history[indexPath.row];
            cell.textLabel.font = [ILTheme regularFont:16];
            cell.textLabel.textColor = [ILTheme textColor];
            cell.textLabel.textAlignment = NSTextAlignmentLeft;
            cell.imageView.image = [ILTheme icon:@"history" size:18];
            cell.imageView.tintColor = [ILTheme secondaryText];
        } else {
            cell.textLabel.text = ILTR(@"Очистить историю");
            cell.textLabel.font = [ILTheme regularFont:16];
            cell.textLabel.textColor = [ILTheme accentColor];
            cell.textLabel.textAlignment = NSTextAlignmentCenter;
            cell.imageView.image = nil;
        }
        return cell;
    }
    if (m == ILSearchModeResults) {
        if (self.filter == 0) {
            ILTrackCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TrackCell" forIndexPath:indexPath];
            ILTrack *t = self.tracks[indexPath.row];
            __weak SearchViewController *weak = self;
            [cell configureWithTrack:t showMore:YES onMore:^{
                SearchViewController *s = weak;
                if (s) ILShowTrackMenu(s, t, nil, nil);
            }];
            return cell;
        }
        ILSearchCardCell *cell = [tableView dequeueReusableCellWithIdentifier:@"CardCell" forIndexPath:indexPath];
        NSArray<ILHomeItem *> *items = [self cardsForFilter];
        if (indexPath.row < (NSInteger)items.count) [cell configureWithItem:items[indexPath.row]];
        return cell;
    }
    return [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    ILSearchMode m = [self mode];
    if (m == ILSearchModeSuggestions) {
        if (indexPath.row < (NSInteger)self.suggestions.count) [self runQueryFromUI:self.suggestions[indexPath.row]];
        return;
    }
    if (m == ILSearchModeHistory) {
        if (indexPath.row < (NSInteger)self.history.count) {
            [self runQueryFromUI:self.history[indexPath.row]];
        } else {
            [[ILStats shared] clearSearchHistory];
            [self reloadHistory];
            [self.tableView reloadData];
            [self updateBackground];
        }
        return;
    }
    if (m == ILSearchModeResults) {
        if (self.filter == 0) {
            if (indexPath.row < (NSInteger)self.tracks.count) {
                [[ILPlayer shared] playTracks:self.tracks startIndex:indexPath.row];
            }
        } else {
            NSArray<ILHomeItem *> *items = [self cardsForFilter];
            if (indexPath.row < (NSInteger)items.count) [self openCard:items[indexPath.row]];
        }
    }
}

- (void)openCard:(ILHomeItem *)item {
    if ([item.kind isEqualToString:@"artist"] || [item.browseId hasPrefix:@"UC"]) {
        ArtistViewController *vc = [[ArtistViewController alloc] initWithBrowseId:item.browseId name:item.title thumbURL:item.coverURLString];
        [self.navigationController pushViewController:vc animated:YES];
        return;
    }
    if (item.browseId.length > 0) {
        ILPlaylist *p = [ILPlaylist new];
        p.browseId = item.browseId;
        p.playlistId = [item.browseId hasPrefix:@"VL"] ? [item.browseId substringFromIndex:2] : @"";
        p.title = item.title;
        p.author = item.subtitle ?: @"";
        p.coverURLString = item.coverURLString ?: @"";
        PlaylistViewController *vc = [[PlaylistViewController alloc] initWithPlaylist:p];
        [self.navigationController pushViewController:vc animated:YES];
    }
}

@end
