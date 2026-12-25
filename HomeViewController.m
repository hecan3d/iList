#import "HomeViewController.h"
#import "Theme.h"
#import "Artwork.h"
#import "InnerTube.h"
#import "Player.h"
#import "PlaylistViewController.h"
#import "HomeCells.h"
#import "ArtistViewController.h"
#import "Localization.h"

#pragma mark - Home VC

@interface HomeViewController ()
@property (nonatomic, strong) NSArray<ILHomeChip *> *chips;
@property (nonatomic, strong) NSArray<ILHomeShelf *> *shelves;
@property (nonatomic, copy) NSString *selectedParams;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, copy) NSString *errorText;
@property (nonatomic, assign) NSUInteger requestSeq;
@property (nonatomic, strong) UIRefreshControl *refresh;
@property (nonatomic, strong) UIView *chipsHeader;
@property (nonatomic, strong) UIScrollView *chipsScroll;
@property (nonatomic, strong) NSMutableArray<UIButton *> *chipButtons;
@property (nonatomic, strong) UIView *bgView;
@property (nonatomic, strong) UILabel *bgLabel;
@property (nonatomic, strong) UIActivityIndicatorView *bgSpinner;
@end

@implementation HomeViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = ILTR(@"Главная");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.tableView.backgroundColor = [ILTheme background];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.rowHeight = 228;
    [self.tableView registerClass:[ILHomeShelfCell class] forCellReuseIdentifier:@"ShelfCell"];
    self.refresh = [[UIRefreshControl alloc] init];
    [self.refresh addTarget:self action:@selector(fetchHome) forControlEvents:UIControlEventValueChanged];
    self.tableView.refreshControl = self.refresh;
    self.chips = @[];
    self.shelves = @[];
    self.chipButtons = [NSMutableArray array];
    [self buildBg];
    [self updateBg];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onAuthChanged) name:ILAuthChangedNotification object:nil];
    [self fetchHome];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self updateBg];
    if (self.shelves.count == 0 && !self.loading) [self fetchHome];
}

- (void)onAuthChanged {
    self.selectedParams = nil;
    self.shelves = @[];
    self.chips = @[];
    [self rebuildChipsHeader];
    [self.tableView reloadData];
    [self fetchHome];
}

- (void)buildBg {
    self.bgView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 360)];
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
    if (size.width < 10) size.width = 414;
    if (size.height < 10) size.height = 560;
    self.bgView.frame = CGRectMake(0, 0, size.width, size.height);
    self.bgSpinner.center = CGPointMake(size.width / 2.0, size.height / 2.0 - 28);
    self.bgLabel.frame = CGRectMake(28, size.height / 2.0 - 4, size.width - 56, 80);
}

- (void)updateBg {
    if (self.shelves.count > 0) {
        self.tableView.backgroundView = nil;
        return;
    }
    [self layoutBg];
    self.tableView.backgroundView = self.bgView;
    if (self.loading) {
        [self.bgSpinner startAnimating];
        self.bgLabel.text = ILTR(@"Загрузка…");
    } else {
        [self.bgSpinner stopAnimating];
        self.bgLabel.text = self.errorText.length ? [NSString stringWithFormat:ILTR(@"%@\nПотяните вниз, чтобы повторить."), self.errorText] : ILTR(@"Пока пусто");
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutBg];
}

#pragma mark - Chips

- (void)rebuildChipsHeader {
    [self.chipButtons removeAllObjects];
    if (self.chips.count == 0) {
        self.chipsHeader = nil;
        self.chipsScroll = nil;
        self.tableView.tableHeaderView = nil;
        return;
    }
    CGFloat w = self.tableView.bounds.size.width;
    if (w < 10) w = 414;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 52)];
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 2, w, 46)];
    scroll.showsHorizontalScrollIndicator = NO;
    scroll.alwaysBounceHorizontal = YES;
    scroll.scrollsToTop = NO;
    UIFont *font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    CGFloat x = 16;
    NSInteger i = 0;
    for (ILHomeChip *chip in self.chips) {
        CGSize ts = [chip.title sizeWithAttributes:@{NSFontAttributeName: font}];
        CGFloat bw = ceil(ts.width) + 32;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(x, 6, bw, 34);
        b.layer.cornerRadius = 17;
        b.titleLabel.font = font;
        [b setTitle:chip.title forState:UIControlStateNormal];
        b.tag = i;
        [b addTarget:self action:@selector(onChipTap:) forControlEvents:UIControlEventTouchUpInside];
        [scroll addSubview:b];
        [self.chipButtons addObject:b];
        x += bw + 8;
        i++;
    }
    scroll.contentSize = CGSizeMake(x + 8, 46);
    [header addSubview:scroll];
    self.chipsHeader = header;
    self.chipsScroll = scroll;
    self.tableView.tableHeaderView = header;
    [self styleChips];
}

- (void)styleChips {
    NSInteger i = 0;
    for (ILHomeChip *chip in self.chips) {
        if (i >= (NSInteger)self.chipButtons.count) break;
        UIButton *b = self.chipButtons[i];
        NSString *selParams = self.selectedParams ?: @"";
        BOOL sel = [chip.params isEqualToString:selParams];
        if (sel) {
            b.backgroundColor = [ILTheme accentColor];
            [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        } else {
            b.backgroundColor = [ILTheme chipBackgroundColor];
            [b setTitleColor:[ILTheme textColor] forState:UIControlStateNormal];
        }
        i++;
    }
}

- (void)onChipTap:(UIButton *)b {
    if (b.tag < 0 || b.tag >= (NSInteger)self.chips.count) return;
    ILHomeChip *chip = self.chips[b.tag];
    if ([chip.params isEqualToString:(self.selectedParams ?: @"")]) {
        self.selectedParams = nil; // toggle off
    } else {
        self.selectedParams = chip.params;
    }
    [self styleChips];
    [self fetchHome];
}

#pragma mark - Fetch

- (void)fetchHome {
    self.requestSeq++;
    NSUInteger seq = self.requestSeq;
    self.loading = YES;
    self.errorText = nil;
    if (self.shelves.count == 0) [self updateBg];
    __weak HomeViewController *weak = self;
    [[ILInnerTube shared] fetchHomeWithParams:self.selectedParams completion:^(ILHomeData *data, NSError *error) {
        HomeViewController *s = weak;
        if (!s || seq != s.requestSeq) return;
        s.loading = NO;
        [s.refresh endRefreshing];
        if (error) {
            if (s.shelves.count == 0) s.errorText = error.localizedDescription ?: ILTR(@"Ошибка сети");
        } else {
            s.shelves = data.shelves ?: @[];
            if (data.chips.count) s.chips = data.chips;
            s.errorText = nil;
            [s rebuildChipsHeader];
            [s.tableView reloadData];
        }
        [s updateBg];
    }];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (NSInteger)self.shelves.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return 1;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 58;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (section >= (NSInteger)self.shelves.count) return nil;
    ILHomeShelf *shelf = self.shelves[section];
    CGFloat w = tableView.bounds.size.width;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 58)];
    v.backgroundColor = [ILTheme background];
    BOOL hasStrap = shelf.strapline.length > 0;
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(20, hasStrap ? 8 : 14, w - 40, 28)];
    title.font = [ILTheme boldFont:22];
    title.textColor = [ILTheme textColor];
    title.text = shelf.title;
    [v addSubview:title];
    if (hasStrap) {
        UILabel *strap = [[UILabel alloc] initWithFrame:CGRectMake(20, 36, w - 40, 14)];
        strap.font = [ILTheme semiboldFont:11];
        strap.textColor = [ILTheme secondaryText];
        strap.text = [shelf.strapline uppercaseString];
        strap.lineBreakMode = NSLineBreakByTruncatingTail;
        [v addSubview:strap];
    }
    return v;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    ILHomeShelfCell *cell = [tableView dequeueReusableCellWithIdentifier:@"ShelfCell" forIndexPath:indexPath];
    if (indexPath.section >= (NSInteger)self.shelves.count) return cell;
    ILHomeShelf *shelf = self.shelves[indexPath.section];
    __weak HomeViewController *weak = self;
    [cell configureWithShelf:shelf onSelect:^(NSInteger index) {
        HomeViewController *s = weak;
        if (!s) return;
        if (index >= 0 && index < (NSInteger)shelf.items.count) {
            [s openItem:shelf.items[index] inShelf:shelf];
        }
    }];
    return cell;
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
