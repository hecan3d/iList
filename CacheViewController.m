#import "CacheViewController.h"
#import "Theme.h"
#import "Cells.h"
#import "Player.h"
#import "TrackMenu.h"
#import "Localization.h"

@interface CacheViewController ()
@property (nonatomic, strong) NSArray<ILTrack *> *tracks;
@property (nonatomic, strong) UILabel *emptyLabel;
@end

@implementation CacheViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = ILTR(@"Кэш");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.backgroundColor = [ILTheme background];
    self.tableView.separatorColor = [ILTheme separatorColor];
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 76, 0, 0);
    self.tableView.rowHeight = 64;
    [self.tableView registerClass:[ILTrackCell class] forCellReuseIdentifier:@"TrackCell"];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:ILTR(@"Очистить") style:UIBarButtonItemStylePlain target:self action:@selector(onClear)];

    UIView *bg = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 300)];
    self.emptyLabel = [[UILabel alloc] initWithFrame:CGRectMake(28, 100, 264, 90)];
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.font = [ILTheme regularFont:15];
    self.emptyLabel.textColor = [ILTheme secondaryText];
    self.emptyLabel.text = ILTR(@"Кэш пуст\nСыгранные треки сохраняются здесь, чтобы играть их без интернета.");
    self.emptyLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [bg addSubview:self.emptyLabel];
    self.tableView.backgroundView = bg;

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadTracks) name:ILDownloadsChangedNotification object:nil];
    [self reloadTracks];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)reloadTracks {
    self.tracks = [[ILPlayer shared] cachedTracks];
    self.tableView.backgroundView.hidden = self.tracks.count > 0;
    self.navigationItem.rightBarButtonItem.enabled = self.tracks.count > 0;
    [self.tableView reloadData];
}

- (void)onClear {
    if (self.tracks.count == 0) return;
    unsigned long long size = [[ILPlayer shared] cacheSize];
    NSString *title = [NSString stringWithFormat:ILTR(@"Очистить весь кэш (%@)?"), [ILTheme formatBytes:size]];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Очистить") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
        [[ILPlayer shared] clearAllCache];
        ILShowToast(self.view, ILTR(@"Кэш очищен"));
    }]];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.tracks.count;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (self.tracks.count == 0) return nil;
    unsigned long long size = [[ILPlayer shared] cacheSize];
    return [NSString stringWithFormat:@"%ld %@ · %@", (long)self.tracks.count,
            self.tracks.count == 1 ? ILTR(@"трек") : (self.tracks.count < 5 ? ILTR(@"трека") : ILTR(@"треков")),
            [ILTheme formatBytes:size]];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    ILTrackCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TrackCell" forIndexPath:indexPath];
    ILTrack *t = self.tracks[indexPath.row];
    __weak CacheViewController *weak = self;
    [cell configureWithTrack:t showMore:YES onMore:^{
        CacheViewController *s = weak;
        if (s) ILShowTrackMenu(s, t, nil, ^{ [s reloadTracks]; });
    }];
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.tracks.count == 0) return;
    [[ILPlayer shared] playTracks:self.tracks startIndex:indexPath.row];
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (@available(iOS 11.0, *)) {
        ILTrack *t = self.tracks[indexPath.row];
        UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:ILTR(@"Удалить") handler:^(UIContextualAction *action, UIView *sourceView, void (^completionHandler)(BOOL)) {
            [[ILPlayer shared] deleteCachedVideo:t.videoId];
            ILShowToast(self.view, ILTR(@"Удалено из кэша"));
            completionHandler(YES);
        }];
        return [UISwipeActionsConfiguration configurationWithActions:@[del]];
    }
    return nil;
}

@end
