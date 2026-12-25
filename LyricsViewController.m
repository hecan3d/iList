#import "LyricsViewController.h"
#import "Localization.h"
#import "Theme.h"
#import "InnerTube.h"
#import "Player.h"

typedef NS_ENUM(NSInteger, ILLyricsState) {
    ILLyricsStateLoading = 0,
    ILLyricsStateSynced,
    ILLyricsStatePlain,
    ILLyricsStateNotFound
};

@interface ILLyricCell : UITableViewCell
@property (nonatomic, strong) UILabel *lineLabel;
- (void)configureWithText:(NSString *)text highlighted:(BOOL)highlighted;
@end

@implementation ILLyricCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _lineLabel = [[UILabel alloc] init];
        _lineLabel.numberOfLines = 0;
        _lineLabel.textAlignment = NSTextAlignmentCenter;
        [self.contentView addSubview:_lineLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat h = self.contentView.bounds.size.height;
    self.lineLabel.frame = CGRectMake(24, 8, w - 48, h - 16);
}

- (void)configureWithText:(NSString *)text highlighted:(BOOL)highlighted {
    self.lineLabel.text = text;
    if (highlighted) {
        self.lineLabel.font = [ILTheme boldFont:18];
        self.lineLabel.textColor = [ILTheme accentColor];
    } else {
        self.lineLabel.font = [ILTheme semiboldFont:17];
        self.lineLabel.textColor = [ILTheme secondaryText];
    }
}

@end

@interface LyricsViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) ILTrack *track;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *artistLabel;
@property (nonatomic, strong) UIView *stateView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *stateLabel;
@property (nonatomic, strong) UILabel *plainLabel;
@property (nonatomic, strong) UIScrollView *plainScroll;
@property (nonatomic, assign) ILLyricsState state;
@property (nonatomic, strong) NSArray<NSNumber *> *times;
@property (nonatomic, strong) NSArray<NSString *> *lines;
@property (nonatomic, assign) NSInteger currentLine;
@end

@implementation LyricsViewController

- (instancetype)initWithTrack:(ILTrack *)track {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _track = track;
        _times = @[];
        _lines = @[];
        _currentLine = -1;
        _state = ILLyricsStateLoading;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [ILTheme background];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:ILTR(@"Готово") style:UIBarButtonItemStyleDone target:self action:@selector(onClose)];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.font = [ILTheme boldFont:20];
    self.titleLabel.textColor = [ILTheme textColor];
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabel.numberOfLines = 2;
    self.titleLabel.text = self.track.title;
    [self.view addSubview:self.titleLabel];

    self.artistLabel = [[UILabel alloc] init];
    self.artistLabel.font = [ILTheme regularFont:15];
    self.artistLabel.textColor = [ILTheme secondaryText];
    self.artistLabel.textAlignment = NSTextAlignmentCenter;
    self.artistLabel.numberOfLines = 1;
    self.artistLabel.text = self.track.artist;
    [self.view addSubview:self.artistLabel];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.backgroundColor = [ILTheme background];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 44;
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, 24, 0);
    [self.tableView registerClass:[ILLyricCell class] forCellReuseIdentifier:@"LyricCell"];
    [self.view addSubview:self.tableView];

    self.stateView = [[UIView alloc] init];
    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    self.spinner.hidesWhenStopped = YES;
    [self.stateView addSubview:self.spinner];
    self.stateLabel = [[UILabel alloc] init];
    self.stateLabel.font = [ILTheme regularFont:15];
    self.stateLabel.textColor = [ILTheme secondaryText];
    self.stateLabel.textAlignment = NSTextAlignmentCenter;
    self.stateLabel.numberOfLines = 0;
    [self.stateView addSubview:self.stateLabel];
    [self.view addSubview:self.stateView];

    self.plainScroll = [[UIScrollView alloc] init];
    self.plainScroll.showsVerticalScrollIndicator = YES;
    self.plainLabel = [[UILabel alloc] init];
    self.plainLabel.numberOfLines = 0;
    self.plainLabel.font = [ILTheme semiboldFont:17];
    self.plainLabel.textColor = [ILTheme textColor];
    self.plainLabel.textAlignment = NSTextAlignmentCenter;
    [self.plainScroll addSubview:self.plainLabel];
    [self.view addSubview:self.plainScroll];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onProgress) name:ILPlayerProgressNotification object:nil];
    [self fetchLyrics];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)onClose {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat W = self.view.bounds.size.width, H = self.view.bounds.size.height;
    CGFloat top = 20.0;
    if (@available(iOS 11.0, *)) top = MAX(self.view.safeAreaInsets.top, 20.0);
    CGFloat bottom = 0.0;
    if (@available(iOS 11.0, *)) bottom = self.view.safeAreaInsets.bottom;
    self.titleLabel.frame = CGRectMake(24, top + 10, W - 48, 48);
    self.artistLabel.frame = CGRectMake(24, top + 60, W - 48, 20);
    CGFloat y = top + 92;
    CGFloat h = H - y - bottom;
    self.tableView.frame = CGRectMake(0, y, W, h);
    self.stateView.frame = CGRectMake(0, y, W, h);
    self.spinner.center = CGPointMake(W / 2.0, h / 2.0 - 30);
    self.stateLabel.frame = CGRectMake(28, h / 2.0 - 4, W - 56, 80);
    self.plainScroll.frame = CGRectMake(0, y, W, h);
    CGSize ps = self.plainScroll.bounds.size;
    CGFloat textW = W - 48;
    CGSize fit = [self.plainLabel sizeThatFits:CGSizeMake(textW, 10000)];
    CGFloat contentH = MAX(ps.height, fit.height + 40);
    self.plainScroll.contentSize = CGSizeMake(W, contentH);
    self.plainLabel.frame = CGRectMake(24, 8, textW, fit.height);
}

- (void)applyState {
    self.tableView.hidden = (self.state != ILLyricsStateSynced);
    self.stateView.hidden = (self.state != ILLyricsStateLoading && self.state != ILLyricsStateNotFound);
    self.plainScroll.hidden = (self.state != ILLyricsStatePlain);
    if (self.state == ILLyricsStateLoading) {
        [self.spinner startAnimating];
        self.stateLabel.text = ILTR(@"Загружаем текст…");
    } else if (self.state == ILLyricsStateNotFound) {
        [self.spinner stopAnimating];
        self.stateLabel.text = ILTR(@"Текст не найден");
    } else {
        [self.spinner stopAnimating];
    }
    [self.view setNeedsLayout];
}

- (void)fetchLyrics {
    self.state = ILLyricsStateLoading;
    [self applyState];
    __weak LyricsViewController *weak = self;
    [[ILInnerTube shared] fetchLyricsForTitle:self.track.title artist:self.track.artist duration:self.track.duration completion:^(NSDictionary *result, NSError *error) {
        LyricsViewController *s = weak;
        if (!s) return;
        NSString *synced = [result[@"syncedLyrics"] isKindOfClass:[NSString class]] ? result[@"syncedLyrics"] : @"";
        NSString *plain = [result[@"plainLyrics"] isKindOfClass:[NSString class]] ? result[@"plainLyrics"] : @"";
        if (!result) {
            s.state = ILLyricsStateNotFound;
            [s applyState];
            return;
        }
        if (synced.length > 0) {
            [s parseSynced:synced];
        }
        if (s.lines.count > 0) {
            s.state = ILLyricsStateSynced;
            s.currentLine = -1;
            [s applyState];
            [s.tableView reloadData];
            [s onProgress];
        } else if (plain.length > 0) {
            s.plainLabel.text = plain;
            s.state = ILLyricsStatePlain;
            [s applyState];
        } else if (synced.length > 0) {
            s.plainLabel.text = synced;
            s.state = ILLyricsStatePlain;
            [s applyState];
        } else {
            s.state = ILLyricsStateNotFound;
            [s applyState];
        }
    }];
}

- (void)parseSynced:(NSString *)lrc {
    NSMutableArray<NSNumber *> *times = [NSMutableArray array];
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    NSRegularExpression *tag = [NSRegularExpression regularExpressionWithPattern:@"\\[(\\d+):(\\d+)(?:[.:](\\d+))?\\]" options:0 error:NULL];
    for (NSString *raw in [lrc componentsSeparatedByString:@"\n"]) {
        NSString *line = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (line.length == 0) continue;
        NSArray<NSTextCheckingResult *> *matches = [tag matchesInString:line options:0 range:NSMakeRange(0, line.length)];
        if (matches.count == 0) continue;
        NSTextCheckingResult *m = matches.firstObject;
        NSInteger mm = [[line substringWithRange:[m rangeAtIndex:1]] integerValue];
        NSInteger ss = [[line substringWithRange:[m rangeAtIndex:2]] integerValue];
        double frac = 0;
        if ([m rangeAtIndex:3].location != NSNotFound) {
            NSString *f = [line substringWithRange:[m rangeAtIndex:3]];
            frac = [f doubleValue] / pow(10.0, (double)f.length);
        }
        NSTextCheckingResult *last = matches.lastObject;
        NSString *text = [[line substringFromIndex:last.range.location + last.range.length] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (text.length == 0) continue;
        [times addObject:@(mm * 60 + ss + frac)];
        [lines addObject:text];
    }
    self.times = times;
    self.lines = lines;
}

- (void)onProgress {
    if (self.state != ILLyricsStateSynced || self.lines.count == 0) return;
    ILPlayer *p = [ILPlayer shared];
    if (!p.currentTrack || ![p.currentTrack.videoId isEqualToString:self.track.videoId]) return;
    if (p.currentTime <= 0) return;
    NSTimeInterval cur = p.currentTime + 0.15;
    NSInteger idx = -1;
    for (NSInteger i = 0; i < (NSInteger)self.times.count; i++) {
        if (self.times[i].doubleValue <= cur) idx = i; else break;
    }
    if (idx != self.currentLine) {
        self.currentLine = idx;
        [self.tableView reloadData];
        if (idx >= 0 && idx < (NSInteger)self.lines.count) {
            [self.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:idx inSection:0] atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
        }
    }
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.lines.count;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    ILLyricCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LyricCell" forIndexPath:indexPath];
    [cell configureWithText:self.lines[indexPath.row] highlighted:(indexPath.row == self.currentLine)];
    return cell;
}

@end
