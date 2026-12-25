#import "QueueViewController.h"
#import "Theme.h"
#import "Cells.h"
#import "Player.h"
#import "TrackMenu.h"
#import "Localization.h"

@implementation QueueViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = ILTR(@"Очередь");
    self.tableView.backgroundColor = [ILTheme background];
    self.tableView.separatorColor = [ILTheme separatorColor];
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 76, 0, 0);
    self.tableView.rowHeight = 64;
    [self.tableView registerClass:[ILTrackCell class] forCellReuseIdentifier:@"TrackCell"];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:ILTR(@"Готово") style:UIBarButtonItemStylePlain target:self action:@selector(onClose)];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onStateChanged) name:ILPlayerStateChangedNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)onClose {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)onStateChanged {
    [self.tableView reloadData];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    ILPlayer *p = [ILPlayer shared];
    NSInteger n = (NSInteger)p.queue.count;
    if (n > 0 && p.currentIndex >= 0 && p.currentIndex < n) {
        [self.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:p.currentIndex inSection:0] atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[ILPlayer shared].queue.count;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    ILTrackCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TrackCell" forIndexPath:indexPath];
    ILPlayer *p = [ILPlayer shared];
    NSArray<ILTrack *> *q = p.queue;
    ILTrack *t = nil;
    if (indexPath.row < (NSInteger)q.count) t = q[indexPath.row];
    __weak QueueViewController *weak = self;
    [cell configureWithTrack:t showMore:YES onMore:^{
        QueueViewController *s = weak;
        if (s && t) ILShowTrackMenu(s, t, nil, nil);
    }];
    [cell setCurrentTrack:(indexPath.row == p.currentIndex)];
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [[ILPlayer shared] playAtIndex:indexPath.row];
    [self.tableView reloadData];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (@available(iOS 11.0, *)) {
        if (indexPath.row == [ILPlayer shared].currentIndex) return nil;
        UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:ILTR(@"Убрать") handler:^(UIContextualAction *action, UIView *sourceView, void (^completionHandler)(BOOL)) {
            [[ILPlayer shared] removeQueueAtIndex:indexPath.row];
            [self.tableView reloadData];
            completionHandler(YES);
        }];
        return [UISwipeActionsConfiguration configurationWithActions:@[del]];
    }
    return nil;
}

@end
