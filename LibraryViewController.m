#import "LibraryViewController.h"
#import "Theme.h"
#import "Cells.h"
#import "InnerTube.h"
#import "Player.h"
#import "PlaylistViewController.h"
#import "CacheViewController.h"
#import "HistoryViewController.h"
#import "StatisticsViewController.h"
#import "Stats.h"
#import "TrackMenu.h"
#import "Localization.h"

@interface ILMenuRowCell : UITableViewCell
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIImageView *chevronView;
- (void)configureWithIcon:(NSString *)icon title:(NSString *)title subtitle:(NSString *)subtitle;
@end

@implementation ILMenuRowCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.tintColor = [ILTheme accentColor];
        [self.contentView addSubview:_iconView];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [ILTheme regularFont:17];
        _titleLabel.textColor = [ILTheme textColor];
        [self.contentView addSubview:_titleLabel];
        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [ILTheme regularFont:13];
        _subtitleLabel.textColor = [ILTheme secondaryText];
        [self.contentView addSubview:_subtitleLabel];
        _chevronView = [[UIImageView alloc] init];
        _chevronView.image = [ILTheme icon:@"chevronRight" size:14];
        _chevronView.tintColor = [ILTheme secondaryText];
        _chevronView.contentMode = UIViewContentModeScaleAspectFit;
        [self.contentView addSubview:_chevronView];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, h = self.contentView.bounds.size.height;
    if (self.subtitleLabel.text.length > 0) {
        _iconView.frame = CGRectMake(16, (h - 26) / 2.0, 26, 26);
        _titleLabel.frame = CGRectMake(56, h / 2.0 - 20, w - 56 - 34, 22);
        _subtitleLabel.frame = CGRectMake(56, h / 2.0 + 1, w - 56 - 34, 18);
    } else {
        _iconView.frame = CGRectMake(16, (h - 26) / 2.0, 26, 26);
        _titleLabel.frame = CGRectMake(56, 0, w - 56 - 34, h);
        _subtitleLabel.frame = CGRectZero;
    }
    _chevronView.frame = CGRectMake(w - 16 - 12, (h - 16) / 2.0, 12, 16);
}

- (void)configureWithIcon:(NSString *)icon title:(NSString *)title subtitle:(NSString *)subtitle {
    self.backgroundColor = [ILTheme cellBackground];
    self.iconView.image = [ILTheme icon:icon size:24];
    self.titleLabel.text = title;
    self.titleLabel.textColor = [ILTheme textColor];
    self.subtitleLabel.text = subtitle;
    [self setNeedsLayout];
}

@end

@interface LibraryViewController ()
@property (nonatomic, strong) NSArray<ILPlaylist *> *playlists;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, copy) NSString *errorText;
@property (nonatomic, strong) UIRefreshControl *refresh;
@property (nonatomic, assign) BOOL needFetch;
@property (nonatomic, copy) NSString *cacheSubtitle;
@end

@implementation LibraryViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = ILTR(@"Медиатека");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.tableView.backgroundColor = [ILTheme groupedBackground];
    self.tableView.separatorColor = [ILTheme separatorColor];
    [self.tableView registerClass:[ILPlaylistCell class] forCellReuseIdentifier:@"PlaylistCell"];
    [self.tableView registerClass:[ILMenuRowCell class] forCellReuseIdentifier:@"MenuCell"];
    self.playlists = @[];
    self.refresh = [[UIRefreshControl alloc] init];
    [self.refresh addTarget:self action:@selector(onPullToRefresh) forControlEvents:UIControlEventValueChanged];
    self.tableView.refreshControl = self.refresh;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onAuthChanged) name:ILAuthChangedNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onPlaylistsChanged) name:ILPlaylistsChangedNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateCacheSubtitle) name:ILDownloadsChangedNotification object:nil];
    [self updateCacheSubtitle];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)updateCacheSubtitle {
    NSInteger n = (NSInteger)[[ILPlayer shared] cachedTracks].count;
    unsigned long long size = [[ILPlayer shared] cacheSize];
    if (n == 0) self.cacheSubtitle = ILTR(@"пусто");
    else self.cacheSubtitle = [NSString stringWithFormat:@"%ld %@ · %@", (long)n,
                               n == 1 ? ILTR(@"трек") : (n < 5 ? ILTR(@"трека") : ILTR(@"треков")), [ILTheme formatBytes:size]];
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self updateCacheSubtitle];
    if (self.needFetch || ([[ILInnerTube shared] isLoggedIn] && self.playlists.count == 0 && !self.loading && !self.errorText)) {
        self.needFetch = NO;
        [self startFetch];
    }
}

- (void)goToAccount {
    self.tabBarController.selectedIndex = 3;
}

- (void)onAuthChanged {
    self.playlists = @[];
    self.errorText = nil;
    self.loading = NO;
    [self.tableView reloadData];
    if ([[ILInnerTube shared] isLoggedIn]) {
        [self startFetch];
    }
}

- (void)onPlaylistsChanged {
    if ([[ILInnerTube shared] isLoggedIn]) [self startFetch];
}

- (void)onPullToRefresh {
    [self startFetch];
}

- (void)startFetch {
    if (![[ILInnerTube shared] isLoggedIn]) {
        self.loading = NO;
        [self.refresh endRefreshing];
        [self.tableView reloadData];
        return;
    }
    if (self.playlists.count == 0) {
        NSArray *cached = [ILInnerTube cachedPlaylists];
        if (cached.count) self.playlists = cached;
    }
    self.loading = YES;
    self.errorText = nil;
    [self.tableView reloadData];
    __weak LibraryViewController *weak = self;
    [[ILInnerTube shared] fetchUserPlaylistsWithCompletion:^(NSArray<ILPlaylist *> *playlists, NSError *error) {
        LibraryViewController *s = weak;
        if (!s) return;
        s.loading = NO;
        [s.refresh endRefreshing];
        if (error) {
            if (s.playlists.count == 0) s.errorText = error.localizedDescription ?: ILTR(@"Ошибка сети");
        } else {
            s.playlists = playlists ?: @[];
            s.errorText = nil;
        }
        [s.tableView reloadData];
    }];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 3; // Кэш, История, Статистика
    if (![[ILInnerTube shared] isLoggedIn]) return 1;
    return 1 + (NSInteger)self.playlists.count; // 0-я строка — «Новый плейлист…»
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? ILTR(@"Библиотека") : ILTR(@"Плейлисты");
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return nil;
    ILInnerTube *it = [ILInnerTube shared];
    if (!it.isLoggedIn) return ILTR(@"Войдите в аккаунт Google, чтобы видеть свои плейлисты и «Мне нравится».");
    if (self.loading && self.playlists.count == 0) return ILTR(@"Загрузка плейлистов…");
    if (self.errorText.length && self.playlists.count == 0) return [NSString stringWithFormat:ILTR(@"%@ Потяните вниз, чтобы повторить."), self.errorText];
    if (self.playlists.count == 0) return ILTR(@"Плейлистов пока нет — создайте их в YouTube Music.");
    return it.accountName.length ? [NSString stringWithFormat:ILTR(@"Аккаунт: %@"), it.accountName] : nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) return 56;
    if ([[ILInnerTube shared] isLoggedIn]) {
        if (indexPath.row == 0) return 54;
        return 72;
    }
    return 50;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    ILInnerTube *it = [ILInnerTube shared];
    if (indexPath.section == 0) {
        ILMenuRowCell *cell = [tableView dequeueReusableCellWithIdentifier:@"MenuCell" forIndexPath:indexPath];
        if (indexPath.row == 0) {
            [cell configureWithIcon:@"download" title:ILTR(@"Кэш и загрузки") subtitle:self.cacheSubtitle ?: ILTR(@"пусто")];
        } else if (indexPath.row == 1) {
            NSInteger n = (NSInteger)[[ILStats shared] historyTracks].count;
            NSString *sub = n == 0 ? ILTR(@"пусто") : [NSString stringWithFormat:@"%ld %@", (long)n, n == 1 ? ILTR(@"трек") : (n < 5 ? ILTR(@"трека") : ILTR(@"треков"))];
            [cell configureWithIcon:@"history" title:ILTR(@"Недавно прослушанное") subtitle:sub];
        } else {
            ILStats *st = [ILStats shared];
            NSInteger plays = [st totalPlays];
            NSString *sub = plays == 0 ? ILTR(@"пока нет данных") : [NSString stringWithFormat:ILTR(@"%ld прослушиваний · %ld треков"), (long)plays, (long)[st uniqueTracksCount]];
            [cell configureWithIcon:@"stats" title:ILTR(@"Статистика") subtitle:sub];
        }
        return cell;
    }
    if (!it.isLoggedIn) {
        static NSString *cid = @"LoginCell";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
            cell.textLabel.textAlignment = NSTextAlignmentCenter;
            cell.textLabel.font = [ILTheme regularFont:17];
            cell.textLabel.textColor = [ILTheme accentColor];
        }
        cell.textLabel.text = ILTR(@"Войти в аккаунт Google");
        cell.backgroundColor = [ILTheme cellBackground];
        return cell;
    }
    if (indexPath.row == 0) {
        ILMenuRowCell *cell = [tableView dequeueReusableCellWithIdentifier:@"MenuCell" forIndexPath:indexPath];
        [cell configureWithIcon:@"add" title:ILTR(@"Новый плейлист…") subtitle:@""];
        return cell;
    }
    NSInteger idx = indexPath.row - 1;
    if (idx >= 0 && idx < (NSInteger)self.playlists.count) {
        ILPlaylistCell *cell = [tableView dequeueReusableCellWithIdentifier:@"PlaylistCell" forIndexPath:indexPath];
        [cell configureWithPlaylist:self.playlists[idx]];
        return cell;
    }
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        UIViewController *vc = nil;
        if (indexPath.row == 0) vc = [CacheViewController new];
        else if (indexPath.row == 1) vc = [HistoryViewController new];
        else vc = [StatisticsViewController new];
        if (vc) [self.navigationController pushViewController:vc animated:YES];
        return;
    }
    if (![[ILInnerTube shared] isLoggedIn]) {
        [self goToAccount];
        return;
    }
    if (indexPath.row == 0) {
        __weak LibraryViewController *weak = self;
        ILPromptCreatePlaylist(self, nil, ^(ILPlaylist *playlist) {
            LibraryViewController *s = weak;
            if (!s || !playlist) return;
            [s startFetch];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                PlaylistViewController *vc = [[PlaylistViewController alloc] initWithPlaylist:playlist];
                [s.navigationController pushViewController:vc animated:YES];
            });
        });
        return;
    }
    NSInteger idx = indexPath.row - 1;
    if (idx < 0 || idx >= (NSInteger)self.playlists.count) return;
    ILPlaylist *p = self.playlists[idx];
    PlaylistViewController *vc = [[PlaylistViewController alloc] initWithPlaylist:p];
    [self.navigationController pushViewController:vc animated:YES];
}

@end
