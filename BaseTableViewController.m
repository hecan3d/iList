#import "BaseTableViewController.h"
#import "MiniPlayerView.h"
#import "Player.h"

@implementation ILTableViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateBottomInset) name:ILPlayerStateChangedNotification object:nil];
    [self updateBottomInset];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self updateBottomInset];
}

- (void)updateBottomInset {
    CGFloat extra = [ILPlayer shared].currentTrack ? ILMiniPlayerHeight : 0.0;
    UIEdgeInsets in = self.tableView.contentInset;
    if (fabs(in.bottom - extra) > 0.5) {
        in.bottom = extra;
        self.tableView.contentInset = in;
        self.tableView.scrollIndicatorInsets = UIEdgeInsetsMake(0, 0, extra, 0);
    }
}

@end
