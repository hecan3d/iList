#import "ArtistViewController.h"
#import "Theme.h"
#import "Artwork.h"
#import "Cells.h"
#import "HomeCells.h"
#import "InnerTube.h"
#import "Player.h"
#import "TrackMenu.h"
#import "PlaylistViewController.h"
#import "ArtistViewController.h"
#import "Localization.h"

@interface ArtistViewController ()
@property (nonatomic, copy) NSString *browseId;
@property (nonatomic, strong) ILArtistPage *page;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, copy) NSString *errorText;
@property (nonatomic, strong) UIRefreshControl *refresh;
@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) UIImageView *photoView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *descLabel;
@property (nonatomic, strong) UIButton *playButton;
@property (nonatomic, strong) UIButton *shuffleButton;
@property (nonatomic, assign) CGFloat lastHeaderWidth;
@property (nonatomic, copy) NSString *coverKey;
@property (nonatomic, strong) UIView *bgView;
@property (nonatomic, strong) UILabel *bgLabel;
@property (nonatomic, strong) UIActivityIndicatorView *bgSpinner;
@property (nonatomic, copy) NSString *initialName;
@property (nonatomic, copy) NSString *initialThumb;
@end

@implementation ArtistViewController

- (instancetype)initWithBrowseId:(NSString *)browseId name:(NSString *)name thumbURL:(NSString *)thumbURL {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        _browseId = [browseId copy];
        _initialName = [name copy];
        _initialThumb = [thumbURL copy];
        _page = [ILArtistPage new];
        _page.name = name ?: @"";
        _page.thumbURL = thumbURL ?: @"";
        _page.topTracks = @[];
        _page.shelves = @[];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.initialName;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.backgroundColor = [ILTheme background];
    self.tableView.separatorColor = [ILTheme separatorColor];
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 76, 0, 0);
    self.tableView.rowHeight = 64;
    [self.tableView registerClass:[ILTrackCell class] forCellReuseIdentifier:@"TrackCell"];
    [self.tableView registerClass:[ILHomeShelfCell class] forCellReuseIdentifier:@"ShelfCell"];
    self.refresh = [[UIRefreshControl alloc] init];
    [self.refresh addTarget:self action:@selector(fetchArtist) forControlEvents:UIControlEventValueChanged];
    self.tableView.refreshControl = self.refresh;
    [self buildHeader];
    [self buildBg];
    [self updateHeader];
    [self updateBg];
    [self fetchArtist];
}

- (void)buildHeader {
    self.headerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 360)];
    self.headerView.backgroundColor = [ILTheme background];
    self.photoView = [[UIImageView alloc] init];
    self.photoView.contentMode = UIViewContentModeScaleAspectFill;
    self.photoView.clipsToBounds = YES;
    self.photoView.layer.cornerRadius = 60;
    self.photoView.backgroundColor = [ILTheme placeholderBackgroundColor];
    [self.headerView addSubview:self.photoView];
    self.nameLabel = [[UILabel alloc] init];
    self.nameLabel.font = [ILTheme boldFont:24];
    self.nameLabel.textColor = [ILTheme textColor];
    self.nameLabel.textAlignment = NSTextAlignmentCenter;
    self.nameLabel.numberOfLines = 2;
    [self.headerView addSubview:self.nameLabel];
    self.descLabel = [[UILabel alloc] init];
    self.descLabel.font = [ILTheme regularFont:13];
    self.descLabel.textColor = [ILTheme secondaryText];
    self.descLabel.textAlignment = NSTextAlignmentCenter;
    self.descLabel.numberOfLines = 5;
    [self.headerView addSubview:self.descLabel];
    self.playButton = [self makePill:ILTR(@"Слушать") icon:@"play" action:@selector(onPlayAll)];
    self.shuffleButton = [self makePill:ILTR(@"Перемешать") icon:@"shuffle" action:@selector(onShuffleAll)];
    [self.headerView addSubview:self.playButton];
    [self.headerView addSubview:self.shuffleButton];
    self.tableView.tableHeaderView = self.headerView;
}

- (UIButton *)makePill:(NSString *)title icon:(NSString *)icon action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.titleLabel.font = [ILTheme semiboldFont:16];
    [b setImage:[ILTheme icon:icon size:16] forState:UIControlStateNormal];
    b.tintColor = [UIColor whiteColor];
    b.backgroundColor = [ILTheme accentColor];
    b.layer.cornerRadius = 22;
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 14);
    b.titleEdgeInsets = UIEdgeInsetsMake(0, 6, 0, -6);
    b.imageEdgeInsets = UIEdgeInsetsMake(0, -4, 0, 4);
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)buildBg {
    self.bgView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 260)];
    self.bgSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    self.bgSpinner.hidesWhenStopped = YES;
    [self.bgView addSubview:self.bgSpinner];
    self.bgLabel = [[UILabel alloc] init];
    self.bgLabel.numberOfLines = 0;
    self.bgLabel.textAlignment = NSTextAlignmentCenter;
    self.bgLabel.font = [ILTheme regularFont:15];
    self.bgLabel.textColor = [ILTheme secondaryText];
    [self.bgView addSubview:self.bgLabel];
}

- (void)layoutBg {
    CGSize size = self.tableView.bounds.size;
    if (size.width < 10) size.width = 320;
    if (size.height < 10) size.height = 320;
    self.bgView.frame = CGRectMake(0, 0, size.width, size.height);
    self.bgSpinner.center = CGPointMake(size.width / 2.0, size.height / 2.0 - 26);
    self.bgLabel.frame = CGRectMake(30, size.height / 2.0 - 4, size.width - 60, 80);
}

- (void)updateBg {
    BOOL has = self.page.topTracks.count > 0 || self.page.shelves.count > 0;
    if (has) { self.tableView.backgroundView = nil; return; }
    [self layoutBg];
    self.tableView.backgroundView = self.bgView;
    if (self.loading) {
        [self.bgSpinner startAnimating];
        self.bgLabel.text = ILTR(@"Загрузка…");
    } else {
        [self.bgSpinner stopAnimating];
        self.bgLabel.text = self.errorText.length ? [NSString stringWithFormat:ILTR(@"%@\nПотяните вниз, чтобы повторить."), self.errorText] : ILTR(@"Нет данных");
    }
}

- (void)relayoutHeader {
    CGFloat w = self.view.bounds.size.width;
    if (w < 10) w = 320;
    CGFloat y = 16;
    self.photoView.frame = CGRectMake((w - 120) / 2.0, y, 120, 120);
    y += 120 + 10;
    NSString *name = self.nameLabel.text ?: @"";
    CGSize ns = [name boundingRectWithSize:CGSizeMake(w - 48, 64) options:NSStringDrawingUsesLineFragmentOrigin attributes:@{NSFontAttributeName: self.nameLabel.font} context:nil].size;
    CGFloat nh = MAX(30, ceil(ns.height));
    self.nameLabel.frame = CGRectMake(24, y, w - 48, nh);
    y += nh + 4;
    NSString *desc = self.descLabel.text ?: @"";
    CGFloat dh = 0;
    if (desc.length) {
        CGSize ds = [desc boundingRectWithSize:CGSizeMake(w - 48, 90) options:NSStringDrawingUsesLineFragmentOrigin attributes:@{NSFontAttributeName: self.descLabel.font} context:nil].size;
        dh = MIN(90, ceil(ds.height));
        self.descLabel.hidden = NO;
        self.descLabel.frame = CGRectMake(24, y, w - 48, dh);
        y += dh + 8;
    } else {
        self.descLabel.hidden = YES;
        self.descLabel.frame = CGRectZero;
    }
    y += 4;
    CGFloat gap = 10, side = 24;
    CGFloat bw = (w - side * 2 - gap) / 2.0;
    self.playButton.frame = CGRectMake(side, y, bw, 44);
    self.shuffleButton.frame = CGRectMake(side + bw + gap, y, bw, 44);
    y += 44 + 16;
    CGRect f = self.headerView.frame;
    f.size.width = w;
    f.size.height = y;
    self.headerView.frame = f;
    self.tableView.tableHeaderView = self.headerView;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (fabs(self.lastHeaderWidth - self.view.bounds.size.width) > 0.5) {
        self.lastHeaderWidth = self.view.bounds.size.width;
        [self relayoutHeader];
    }
    [self layoutBg];
}

- (void)updateHeader {
    ILArtistPage *p = self.page;
    self.nameLabel.text = p.name.length ? p.name : self.initialName;
    self.descLabel.text = p.desc ?: @"";
    BOOL has = p.topTracks.count > 0;
    self.playButton.enabled = has;
    self.playButton.alpha = has ? 1.0 : 0.45;
    self.shuffleButton.enabled = has;
    self.shuffleButton.alpha = has ? 1.0 : 0.45;
    NSString *url = p.thumbURL.length ? p.thumbURL : self.initialThumb;
    if (url.length == 0) {
        self.photoView.image = [ILArtwork placeholderArtwork];
    } else if (![self.coverKey isEqualToString:url]) {
        self.coverKey = url;
        self.photoView.image = [ILArtwork placeholderArtwork];
        __weak ArtistViewController *weak = self;
        [ILArtwork imageForURLString:url completion:^(UIImage *image) {
            ArtistViewController *s = weak;
            if (s && image && [s.coverKey isEqualToString:url]) s.photoView.image = image;
        }];
    }
    [self relayoutHeader];
}

- (void)fetchArtist {
    self.loading = YES;
    self.errorText = nil;
    if (!self.page.topTracks.count && !self.page.shelves.count) [self updateBg];
    __weak ArtistViewController *weak = self;
    [[ILInnerTube shared] fetchArtist:self.browseId completion:^(ILArtistPage *page, NSError *error) {
        ArtistViewController *s = weak;
        if (!s) return;
        s.loading = NO;
        [s.refresh endRefreshing];
        if (error && !page) {
            if (!s.page.topTracks.count && !s.page.shelves.count) s.errorText = error.localizedDescription ?: ILTR(@"Ошибка сети");
        } else if (page) {
            if (page.desc.length == 0) page.desc = s.page.desc;
            if (page.thumbURL.length == 0) page.thumbURL = s.initialThumb;
            if (page.name.length == 0) page.name = s.initialName;
            s.page = page;
            s.errorText = nil;
        }
        [s updateHeader];
        [s.tableView reloadData];
        [s updateBg];
    }];
}

- (void)onPlayAll {
    if (self.page.topTracks.count == 0) return;
    [[ILPlayer shared] playTracks:self.page.topTracks startIndex:0];
}

- (void)onShuffleAll {
    NSArray *list = self.page.topTracks;
    if (list.count == 0) return;
    [[ILPlayer shared] setShuffleEnabled:YES];
    [[ILPlayer shared] playTracks:list startIndex:(NSInteger)arc4random_uniform((uint32_t)list.count)];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    NSInteger s = self.page.topTracks.count > 0 ? 1 : 0;
    return s + (NSInteger)self.page.shelves.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    BOOL tracksSection = self.page.topTracks.count > 0;
    if (tracksSection && section == 0) return (NSInteger)self.page.topTracks.count;
    return 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    BOOL tracksSection = self.page.topTracks.count > 0;
    if (tracksSection && section == 0) return ILTR(@"Популярные треки");
    NSInteger idx = section - (tracksSection ? 1 : 0);
    if (idx >= 0 && idx < (NSInteger)self.page.shelves.count) return self.page.shelves[idx].title;
    return nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL tracksSection = self.page.topTracks.count > 0;
    if (tracksSection && indexPath.section == 0) return 64;
    return 228;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL tracksSection = self.page.topTracks.count > 0;
    if (tracksSection && indexPath.section == 0) {
        ILTrackCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TrackCell" forIndexPath:indexPath];
        ILTrack *t = self.page.topTracks[indexPath.row];
        __weak ArtistViewController *weak = self;
        [cell configureWithTrack:t showMore:YES onMore:^{
            ArtistViewController *s = weak;
            if (s) ILShowTrackMenu(s, t, nil, nil);
        }];
        return cell;
    }
    ILHomeShelfCell *cell = [tableView dequeueReusableCellWithIdentifier:@"ShelfCell" forIndexPath:indexPath];
    NSInteger idx = indexPath.section - (tracksSection ? 1 : 0);
    if (idx < 0 || idx >= (NSInteger)self.page.shelves.count) return cell;
    ILHomeShelf *shelf = self.page.shelves[idx];
    __weak ArtistViewController *weak = self;
    [cell configureWithShelf:shelf onSelect:^(NSInteger index) {
        ArtistViewController *s = weak;
        if (s && index >= 0 && index < (NSInteger)shelf.items.count) [s openItem:shelf.items[index] inShelf:shelf];
    }];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    BOOL tracksSection = self.page.topTracks.count > 0;
    if (tracksSection && indexPath.section == 0) {
        if (indexPath.row < (NSInteger)self.page.topTracks.count) {
            [[ILPlayer shared] playTracks:self.page.topTracks startIndex:indexPath.row];
        }
    }
}

- (void)openItem:(ILHomeItem *)item inShelf:(ILHomeShelf *)shelf {
    if (item.browseId.length > 0) {
        if ([item.kind isEqualToString:@"artist"] || [item.browseId hasPrefix:@"UC"]) {
            ArtistViewController *vc = [[ArtistViewController alloc] initWithBrowseId:item.browseId name:item.title thumbURL:item.coverURLString];
            [self.navigationController pushViewController:vc animated:YES];
            return;
        }
        ILPlaylist *p = [ILPlaylist new];
        p.browseId = item.browseId;
        p.playlistId = [item.browseId hasPrefix:@"VL"] ? [item.browseId substringFromIndex:2] : @"";
        p.title = item.title;
        p.author = item.subtitle ?: @"";
        p.coverURLString = item.coverURLString ?: @"";
        PlaylistViewController *vc = [[PlaylistViewController alloc] initWithPlaylist:p];
        [self.navigationController pushViewController:vc animated:YES];
        return;
    }
    if (item.videoId.length == 11) {
        NSMutableArray<ILTrack *> *tracks = [NSMutableArray array];
        NSInteger start = 0;
        for (ILHomeItem *it in shelf.items) {
            if (it.videoId.length != 11) continue;
            if (it == item) start = (NSInteger)tracks.count;
            [tracks addObject:[ILTrack trackWithVideoId:it.videoId title:it.title artist:it.subtitle duration:0]];
        }
        if (tracks.count > 0) [[ILPlayer shared] playTracks:tracks startIndex:start];
    }
}

@end
