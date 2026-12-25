#import "PlaylistViewController.h"
#import "Theme.h"
#import "Cells.h"
#import "Artwork.h"
#import "InnerTube.h"
#import "Player.h"
#import "Stats.h"
#import "TrackMenu.h"

typedef NS_ENUM(NSInteger, ILPlaylistSortMode) {
    ILPlaylistSortOriginal = 0,
    ILPlaylistSortDateAdded = 1,
    ILPlaylistSortTitle = 2,
    ILPlaylistSortArtist = 3,
    ILPlaylistSortAlbum = 4,
    ILPlaylistSortDuration = 5,
    ILPlaylistSortYear = 6,
    ILPlaylistSortMostPlayed = 7,
    ILPlaylistSortLastUsed = 8,
    ILPlaylistSortListeningTime = 9
};

@interface PlaylistViewController () <UISearchResultsUpdating, UISearchBarDelegate>
@property (nonatomic, strong) ILPlaylist *playlist;
@property (nonatomic, strong) ILPlaylist *full;
@property (nonatomic, strong) NSArray<ILTrack *> *tracks;
@property (nonatomic, strong) NSArray<ILTrack *> *displayedTracks;
@property (nonatomic, assign) NSInteger sortMode;
@property (nonatomic, assign) BOOL sortAscending;
@property (nonatomic, copy) NSString *searchQuery;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, copy) NSString *errorText;
@property (nonatomic, strong) UIRefreshControl *refresh;
@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UILabel *headerTitle;
@property (nonatomic, strong) UILabel *headerAuthor;
@property (nonatomic, strong) UILabel *headerCount;
@property (nonatomic, strong) UIButton *playButton;
@property (nonatomic, strong) UIButton *shuffleButton;
@property (nonatomic, strong) UIView *bgView;
@property (nonatomic, strong) UILabel *bgLabel;
@property (nonatomic, strong) UIActivityIndicatorView *bgSpinner;
@property (nonatomic, copy) NSString *coverKey;
@property (nonatomic, assign) CGFloat lastHeaderWidth;
@property (nonatomic, strong) UIBarButtonItem *sortItem;
@property (nonatomic, strong) UIBarButtonItem *menuItem;
@end

@implementation PlaylistViewController

- (instancetype)initWithPlaylist:(ILPlaylist *)playlist {
    self = [super initWithStyle:UITableViewStylePlain];
    if (self) {
        _playlist = playlist;
        _full = playlist;
        _tracks = @[];
        _displayedTracks = @[];
        NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
        id sm = [d objectForKey:@"il_playlist_sort_mode"];
        id sa = [d objectForKey:@"il_playlist_sort_asc"];
        _sortMode = sm ? [sm integerValue] : ILPlaylistSortOriginal;
        _sortAscending = sa ? [sa boolValue] : YES;
        _searchQuery = @"";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.playlist.title;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.backgroundColor = [ILTheme background];
    self.tableView.separatorColor = [ILTheme separatorColor];
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 76, 0, 0);
    self.tableView.rowHeight = 64;
    [self.tableView registerClass:[ILTrackCell class] forCellReuseIdentifier:@"TrackCell"];
    self.refresh = [[UIRefreshControl alloc] init];
    [self.refresh addTarget:self action:@selector(fetchTracks) forControlEvents:UIControlEventValueChanged];
    self.tableView.refreshControl = self.refresh;

    // Сортировка (и меню для своих плейлистов)
    self.sortItem = [[UIBarButtonItem alloc] initWithImage:[ILTheme icon:@"sort" size:22] style:UIBarButtonItemStylePlain target:self action:@selector(onSort)];
    self.navigationItem.rightBarButtonItems = @[self.sortItem];

    // Поиск по плейлисту
    self.definesPresentationContext = YES;
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.dimsBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"Поиск в плейлисте";
    self.searchController.searchBar.tintColor = [ILTheme accentColor];
    self.searchController.searchBar.delegate = self;
    if (@available(iOS 11.0, *)) {
        self.navigationItem.searchController = self.searchController;
        self.navigationItem.hidesSearchBarWhenScrolling = YES;
    }

    [self buildHeader];
    [self buildBg];
    [self updateHeader];
    [self updateBg];
    [self fetchTracks];
}

- (void)buildHeader {
    self.headerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 340)];
    self.headerView.backgroundColor = [ILTheme background];
    self.coverView = [[UIImageView alloc] init];
    self.coverView.contentMode = UIViewContentModeScaleAspectFill;
    self.coverView.clipsToBounds = YES;
    self.coverView.layer.cornerRadius = 6;
    self.coverView.backgroundColor = [UIColor colorWithWhite:0.92 alpha:1];
    [self.headerView addSubview:self.coverView];
    self.headerTitle = [[UILabel alloc] init];
    self.headerTitle.font = [ILTheme boldFont:22];
    self.headerTitle.textColor = [ILTheme textColor];
    self.headerTitle.textAlignment = NSTextAlignmentCenter;
    self.headerTitle.numberOfLines = 2;
    [self.headerView addSubview:self.headerTitle];
    self.headerAuthor = [[UILabel alloc] init];
    self.headerAuthor.font = [ILTheme regularFont:15];
    self.headerAuthor.textColor = [ILTheme secondaryText];
    self.headerAuthor.textAlignment = NSTextAlignmentCenter;
    self.headerAuthor.numberOfLines = 1;
    [self.headerView addSubview:self.headerAuthor];
    self.headerCount = [[UILabel alloc] init];
    self.headerCount.font = [ILTheme regularFont:13];
    self.headerCount.textColor = [ILTheme secondaryText];
    self.headerCount.textAlignment = NSTextAlignmentCenter;
    [self.headerView addSubview:self.headerCount];

    self.playButton = [self makePillButton:@"Слушать" icon:@"play" action:@selector(onPlayAll)];
    self.shuffleButton = [self makePillButton:@"Перемешать" icon:@"shuffle" action:@selector(onShuffleAll)];
    [self.headerView addSubview:self.playButton];
    [self.headerView addSubview:self.shuffleButton];
    self.tableView.tableHeaderView = self.headerView;
}

- (UIButton *)makePillButton:(NSString *)title icon:(NSString *)icon action:(SEL)action {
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
    self.bgView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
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
    if (size.height < 10) size.height = 300;
    self.bgView.frame = CGRectMake(0, 0, size.width, size.height);
    self.bgSpinner.center = CGPointMake(size.width / 2.0, size.height / 2.0 - 26);
    self.bgLabel.frame = CGRectMake(30, size.height / 2.0 - 4, size.width - 60, 80);
}

- (void)updateBg {
    if (self.displayedTracks.count > 0) {
        self.tableView.backgroundView = nil;
        return;
    }
    [self layoutBg];
    self.tableView.backgroundView = self.bgView;
    if (self.loading && self.tracks.count == 0) {
        [self.bgSpinner startAnimating];
        self.bgLabel.text = @"Загрузка треков…";
    } else {
        [self.bgSpinner stopAnimating];
        if (self.errorText.length && self.tracks.count == 0) {
            self.bgLabel.text = [NSString stringWithFormat:@"%@\nПотяните вниз, чтобы повторить.", self.errorText];
        } else if (self.searchQuery.length > 0 && self.tracks.count > 0) {
            self.bgLabel.text = @"Ничего не найдено";
        } else {
            self.bgLabel.text = @"В плейлисте нет треков";
        }
    }
}

- (void)relayoutHeader {
    CGFloat w = self.view.bounds.size.width;
    if (w < 10) w = 320;
    CGFloat cover = 170;
    CGFloat y = 16;
    self.coverView.frame = CGRectMake((w - cover) / 2.0, y, cover, cover);
    y += cover + 12;
    NSString *title = self.headerTitle.text ?: @"";
    CGFloat titleW = w - 48;
    CGSize titleSize = [title boundingRectWithSize:CGSizeMake(titleW, 60) options:NSStringDrawingUsesLineFragmentOrigin
                                        attributes:@{NSFontAttributeName: self.headerTitle.font} context:nil].size;
    CGFloat titleH = ceil(titleSize.height);
    if (titleH < 26) titleH = 26;
    self.headerTitle.frame = CGRectMake(24, y, titleW, titleH);
    y += titleH + 4;
    self.headerAuthor.frame = CGRectMake(24, y, w - 48, 20);
    y += 22;
    self.headerCount.frame = CGRectMake(24, y, w - 48, 18);
    y += 20 + 12;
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
    ILPlaylist *p = self.full ?: self.playlist;
    self.headerTitle.text = p.title;
    self.headerAuthor.text = p.author;
    BOOL isAlbum = [p.browseId hasPrefix:@"MPRE"];
    NSInteger n = (NSInteger)self.tracks.count;
    if (n > 0 || p.trackCount > 0) {
        if (n == 0) n = p.trackCount;
        NSString *kind = isAlbum ? @"Альбом" : @"Плейлист";
        self.headerCount.text = [NSString stringWithFormat:@"%@ • %ld %@", kind, (long)n, isAlbum ? [self tracksWord:n] : [self songsWord:n]];
    } else {
        self.headerCount.text = isAlbum ? @"Альбом" : @"Плейлист";
    }
    BOOL has = self.displayedTracks.count > 0;
    self.playButton.enabled = has;
    self.playButton.alpha = has ? 1.0 : 0.45;
    self.shuffleButton.enabled = has;
    self.shuffleButton.alpha = has ? 1.0 : 0.45;
    [self updateNavButtons];
    NSString *cover = p.coverURLString ?: @"";
    if (cover.length == 0 && self.tracks.count > 0 && !p.isLiked) {
        cover = [ILArtwork largeThumbForVideoId:self.tracks.firstObject.videoId];
    }
    if (cover.length == 0) {
        self.coverKey = p.isLiked ? @"liked" : @"placeholder";
        self.coverView.image = p.isLiked ? [ILArtwork likedPlaceholder] : [ILArtwork placeholderArtwork];
    } else if (![self.coverKey isEqualToString:cover]) {
        self.coverKey = cover;
        self.coverView.image = [ILArtwork placeholderArtwork];
        __weak PlaylistViewController *weak = self;
        [ILArtwork imageForURLString:cover completion:^(UIImage *image) {
            PlaylistViewController *s = weak;
            if (s && image && [s.coverKey isEqualToString:cover]) s.coverView.image = image;
        }];
    }
    [self relayoutHeader];
}

- (NSString *)songsWord:(NSInteger)n {
    NSInteger m10 = n % 10, m100 = n % 100;
    if (m10 == 1 && m100 != 11) return @"песня";
    if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return @"песни";
    return @"песен";
}

- (NSString *)tracksWord:(NSInteger)n {
    NSInteger m10 = n % 10, m100 = n % 100;
    if (m10 == 1 && m100 != 11) return @"трек";
    if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return @"трека";
    return @"треков";
}

#pragma mark - Sort & filter

- (NSString *)normalized:(NSString *)s {
    return [[s ?: @"" lowercaseString] stringByReplacingOccurrencesOfString:@"ё" withString:@"е"];
}

- (void)applySortAndFilter {
    NSArray<ILTrack *> *base = self.tracks ?: @[];
    NSString *q = [self normalized:self.searchQuery];
    NSMutableArray<ILTrack *> *list = [NSMutableArray arrayWithCapacity:base.count];
    for (ILTrack *t in base) {
        if (q.length) {
            NSString *hay = [self normalized:[NSString stringWithFormat:@"%@ %@ %@", t.title ?: @"", t.artist ?: @"", t.album ?: @""]];
            if ([hay rangeOfString:q].location == NSNotFound) continue;
        }
        [list addObject:t];
    }
    BOOL asc = self.sortAscending;
    switch (self.sortMode) {
        case ILPlaylistSortOriginal:
            break;
        case ILPlaylistSortDateAdded:
            if (!asc) list = [[[list reverseObjectEnumerator] allObjects] mutableCopy];
            break;
        case ILPlaylistSortTitle:
        case ILPlaylistSortArtist:
        case ILPlaylistSortAlbum: {
            NSInteger mode = self.sortMode;
            self.displayedTracks = [list sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(ILTrack *a, ILTrack *b) {
                NSString *ka = mode == ILPlaylistSortTitle ? a.title : (mode == ILPlaylistSortArtist ? a.artist : a.album);
                NSString *kb = mode == ILPlaylistSortTitle ? b.title : (mode == ILPlaylistSortArtist ? b.artist : b.album);
                if (ka.length == 0) ka = @"\uffff";
                if (kb.length == 0) kb = @"\uffff";
                NSComparisonResult r = [ka localizedCaseInsensitiveCompare:kb];
                return asc ? r : (NSComparisonResult)(-r);
            }];
            return;
        }
        case ILPlaylistSortDuration:
        case ILPlaylistSortYear:
        case ILPlaylistSortMostPlayed:
        case ILPlaylistSortLastUsed:
        case ILPlaylistSortListeningTime: {
            NSInteger mode = self.sortMode;
            self.displayedTracks = [list sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(ILTrack *a, ILTrack *b) {
                double va = 0, vb = 0;
                switch (mode) {
                    case ILPlaylistSortDuration:
                        va = a.duration > 0 ? a.duration : 1e12; vb = b.duration > 0 ? b.duration : 1e12; break;
                    case ILPlaylistSortYear:
                        va = a.year > 0 ? a.year : 1e12; vb = b.year > 0 ? b.year : 1e12; break;
                    case ILPlaylistSortMostPlayed:
                        va = [[ILStats shared] playCountForVideo:a.videoId]; vb = [[ILStats shared] playCountForVideo:b.videoId]; break;
                    case ILPlaylistSortLastUsed:
                        va = [[ILStats shared] lastPlayedForVideo:a.videoId]; vb = [[ILStats shared] lastPlayedForVideo:b.videoId]; break;
                    default:
                        va = [[ILStats shared] listeningTimeForVideo:a.videoId]; vb = [[ILStats shared] listeningTimeForVideo:b.videoId]; break;
                }
                if (va == vb) return NSOrderedSame;
                NSComparisonResult r = va < vb ? NSOrderedAscending : NSOrderedDescending;
                return asc ? r : (NSComparisonResult)(-r);
            }];
            return;
        }
        default: break;
    }
    self.displayedTracks = [list copy];
}

- (BOOL)isOwnPlaylist {
    ILInnerTube *tube = [ILInnerTube shared];
    ILPlaylist *p = self.full ?: self.playlist;
    if (!tube.isLoggedIn || p.isLiked) return NO;
    if ([p.browseId hasPrefix:@"MPRE"]) return NO;
    if ([p.author isEqualToString:(tube.accountName ?: @"")]) return YES;
    return [p.browseId hasPrefix:@"VLPL"] || [p.browseId hasPrefix:@"VLOLAK"];
}

- (void)updateNavButtons {
    if (self.isOwnPlaylist) {
        if (!self.menuItem) {
            self.menuItem = [[UIBarButtonItem alloc] initWithImage:[ILTheme icon:@"more" size:22] style:UIBarButtonItemStylePlain target:self action:@selector(onPlaylistMenu)];
        }
        self.navigationItem.rightBarButtonItems = @[self.sortItem, self.menuItem];
    } else {
        self.navigationItem.rightBarButtonItems = @[self.sortItem];
    }
}

- (void)onPlaylistMenu {
    ILPlaylist *p = self.full ?: self.playlist;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:p.title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"Переименовать…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self promptRename];
        });
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Удалить плейлист" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self confirmDelete];
        });
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Обновить" style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
        [self fetchTracks];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)promptRename {
    ILPlaylist *p = self.full ?: self.playlist;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Переименовать плейлист" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = p.title;
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    __weak PlaylistViewController *weak = self;
    [a addAction:[UIAlertAction actionWithTitle:@"Сохранить" style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
        PlaylistViewController *s = weak;
        if (!s) return;
        NSString *name = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (name.length == 0 || [name isEqualToString:p.title]) return;
        [[ILInnerTube shared] renamePlaylist:p title:name completion:^(NSError *error) {
            if (error) { ILShowToast(s.view, error.localizedDescription ?: @"Не удалось переименовать"); return; }
            s.full.title = name;
            s.playlist.title = name;
            s.title = name;
            [s updateHeader];
            ILShowToast(s.view, @"Плейлист переименован");
        }];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)confirmDelete {
    ILPlaylist *p = self.full ?: self.playlist;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Удалить плейлист «%@»?", p.title]
                                                              message:@"Треки останутся в YouTube Music, удалится только плейлист."
                                                       preferredStyle:UIAlertControllerStyleAlert];
    __weak PlaylistViewController *weak = self;
    [a addAction:[UIAlertAction actionWithTitle:@"Удалить" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
        PlaylistViewController *s = weak;
        if (!s) return;
        [[ILInnerTube shared] deletePlaylist:p completion:^(NSError *error) {
            if (error) { ILShowToast(s.view, error.localizedDescription ?: @"Не удалось удалить"); return; }
            [s.navigationController popViewControllerAnimated:YES];
        }];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)saveSortPrefs {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:@(self.sortMode) forKey:@"il_playlist_sort_mode"];
    [d setObject:@(self.sortAscending) forKey:@"il_playlist_sort_asc"];
}

- (void)onSort {
    NSArray<NSString *> *titles = @[@"Порядок плейлиста", @"Недавно добавленные", @"Название", @"Исполнитель",
                                    @"Альбом", @"Длительность", @"Год", @"Чаще всего воспроизводимые",
                                    @"Последнее использование", @"Время прослушивания"];
    NSMutableString *title = [NSMutableString stringWithString:@"Порядок плейлиста"];
    if (self.sortMode != ILPlaylistSortOriginal && self.sortMode != ILPlaylistSortDateAdded) {
        [title appendFormat:@"\n%@", self.sortAscending ? @"по возрастанию ↑" : @"по убыванию ↓"];
    }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    if (self.sortMode != ILPlaylistSortOriginal && self.sortMode != ILPlaylistSortDateAdded) {
        NSString *dirTitle = self.sortAscending ? @"Сортировать по убыванию ↓" : @"Сортировать по возрастанию ↑";
        [a addAction:[UIAlertAction actionWithTitle:dirTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            self.sortAscending = !self.sortAscending;
            [self saveSortPrefs];
            [self applySortAndFilter];
            [self.tableView reloadData];
            [self updateBg];
        }]];
    }
    __weak PlaylistViewController *weak = self;
    for (NSInteger mode = 0; mode < (NSInteger)titles.count; mode++) {
        BOOL selected = (mode == self.sortMode);
        NSString *t = [NSString stringWithFormat:@"%@%@", selected ? @"✓ " : @"", titles[mode]];
        [a addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            PlaylistViewController *s = weak;
            if (!s) return;
            if (s.sortMode == mode) {
                s.sortAscending = !s.sortAscending;
            } else {
                s.sortMode = mode;
                if (mode == ILPlaylistSortMostPlayed || mode == ILPlaylistSortLastUsed || mode == ILPlaylistSortListeningTime || mode == ILPlaylistSortDateAdded) {
                    s.sortAscending = NO; // сначала самые «горячие» / новые
                } else {
                    s.sortAscending = YES;
                }
            }
            [s saveSortPrefs];
            [s applySortAndFilter];
            [s.tableView reloadData];
            [s updateBg];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    self.searchQuery = searchController.searchBar.text ?: @"";
    [self applySortAndFilter];
    [self.tableView reloadData];
    [self updateBg];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

#pragma mark - Fetch

- (void)fetchTracks {
    self.loading = YES;
    self.errorText = nil;
    if (self.tracks.count == 0) [self updateBg];
    __weak PlaylistViewController *weak = self;
    [[ILInnerTube shared] browsePlaylist:self.playlist completion:^(ILPlaylist *full, NSArray<ILTrack *> *tracks, NSError *error) {
        PlaylistViewController *s = weak;
        if (!s) return;
        s.loading = NO;
        [s.refresh endRefreshing];
        if (error && (tracks == nil || tracks.count == 0)) {
            if (s.tracks.count == 0) s.errorText = error.localizedDescription ?: @"Ошибка сети";
        } else {
            if (full) {
                s.full = full;
                if (full.title.length) s.title = full.title;
            }
            s.tracks = tracks ?: @[];
            s.errorText = nil;
        }
        [s applySortAndFilter];
        [s updateHeader];
        [s.tableView reloadData];
        [s updateBg];
    }];
}

- (void)onPlayAll {
    if (self.displayedTracks.count == 0) return;
    [[ILPlayer shared] playTracks:self.displayedTracks startIndex:0];
}

- (void)onShuffleAll {
    NSArray *list = self.displayedTracks;
    if (list.count == 0) return;
    [[ILPlayer shared] setShuffleEnabled:YES];
    NSInteger start = (NSInteger)arc4random_uniform((uint32_t)list.count);
    [[ILPlayer shared] playTracks:list startIndex:start];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.displayedTracks.count;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    ILTrackCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TrackCell" forIndexPath:indexPath];
    ILTrack *t = self.displayedTracks[indexPath.row];
    __weak PlaylistViewController *weak = self;
    [cell configureWithTrack:t showMore:YES onMore:^{
        PlaylistViewController *s = weak;
        if (!s) return;
        ILShowTrackMenu(s, t, s.full, ^{
            [s fetchTracks];
        });
    }];
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row >= (NSInteger)self.displayedTracks.count) return;
    [[ILPlayer shared] playTracks:self.displayedTracks startIndex:indexPath.row];
}

@end
