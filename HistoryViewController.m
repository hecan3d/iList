#import "HistoryViewController.h"
#import "Theme.h"
#import "Cells.h"
#import "Player.h"
#import "Stats.h"
#import "TrackMenu.h"
#import "Localization.h"

@interface HistoryViewController ()
@property (nonatomic, strong) NSArray<ILTrack *> *tracks;
@property (nonatomic, strong) UILabel *emptyLabel;
@end

@implementation HistoryViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = ILTR(@"Недавно прослушанное");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.backgroundColor = [ILTheme background];
    self.tableView.separatorColor = [ILTheme separatorColor];
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 76, 0, 0);
    self.tableView.rowHeight = 64;
    [self.tableView registerClass:[ILTrackCell class] forCellReuseIdentifier:@"TrackCell"];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:ILTR(@"Очистить") style:UIBarButtonItemStylePlain target:self action:@selector(onClear)];

    UIView *bg = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 300)];
    self.emptyLabel = [[UILabel alloc] initWithFrame:CGRectMake(28, 100, 264, 80)];
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.font = [ILTheme regularFont:15];
    self.emptyLabel.textColor = [ILTheme secondaryText];
    self.emptyLabel.text = ILTR(@"Вы ещё ничего не слушали\nСыгранные треки появятся здесь.");
    self.emptyLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [bg addSubview:self.emptyLabel];
    self.tableView.backgroundView = bg;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadData];
}

- (void)reloadData {
    self.tracks = [[ILStats shared] historyTracks];
    self.tableView.backgroundView.hidden = self.tracks.count > 0;
    self.navigationItem.rightBarButtonItem.enabled = self.tracks.count > 0;
    [self.tableView reloadData];
}

- (void)onClear {
    if (self.tracks.count == 0) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:ILTR(@"Очистить историю прослушивания?") message:ILTR(@"Статистика и счётчики останутся.") preferredStyle:UIAlertControllerStyleActionSheet];
    __weak HistoryViewController *weak = self;
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Очистить") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
        [[ILStats shared] clearHistory];
        [weak reloadData];
        ILShowToast(weak.view, ILTR(@"История очищена"));
    }]];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.tracks.count;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    ILTrackCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TrackCell" forIndexPath:indexPath];
    ILTrack *t = self.tracks[indexPath.row];
    __weak HistoryViewController *weak = self;
    [cell configureWithTrack:t showMore:YES onMore:^{
        HistoryViewController *s = weak;
        if (s) ILShowTrackMenu(s, t, nil, ^{ [s reloadData]; });
    }];
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row >= (NSInteger)self.tracks.count) return;
    [[ILPlayer shared] playTracks:self.tracks startIndex:indexPath.row];
}

@end
