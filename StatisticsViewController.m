#import "StatisticsViewController.h"
#import "Theme.h"
#import "Player.h"
#import "Stats.h"
#import "Localization.h"

@interface ILStatRowCell : UITableViewCell
@property (nonatomic, strong) UILabel *rankLabel;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UILabel *valueLabel;
- (void)configureWithRank:(NSString *)rank title:(NSString *)title subtitle:(NSString *)subtitle value:(NSString *)value;
@end

@implementation ILStatRowCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleDefault;
        _rankLabel = [[UILabel alloc] init];
        _rankLabel.font = [ILTheme boldFont:16];
        _rankLabel.textColor = [ILTheme secondaryText];
        _rankLabel.textAlignment = NSTextAlignmentCenter;
        [self.contentView addSubview:_rankLabel];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [ILTheme semiboldFont:16];
        _titleLabel.textColor = [ILTheme textColor];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_titleLabel];
        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [ILTheme regularFont:12];
        _subtitleLabel.textColor = [ILTheme secondaryText];
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_subtitleLabel];
        _valueLabel = [[UILabel alloc] init];
        _valueLabel.font = [ILTheme regularFont:12];
        _valueLabel.textColor = [ILTheme secondaryText];
        _valueLabel.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_valueLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, h = self.contentView.bounds.size.height;
    _rankLabel.frame = CGRectMake(8, 0, 34, h);
    CGFloat tx = 48;
    CGFloat vw = 92;
    _valueLabel.frame = CGRectMake(w - 12 - vw, 0, vw, h);
    CGFloat tw = w - tx - 12 - vw - 6;
    _titleLabel.frame = CGRectMake(tx, h / 2.0 - 20, tw, 20);
    _subtitleLabel.frame = CGRectMake(tx, h / 2.0 + 1, tw, 16);
}

- (void)configureWithRank:(NSString *)rank title:(NSString *)title subtitle:(NSString *)subtitle value:(NSString *)value {
    self.backgroundColor = [ILTheme cellBackground];
    self.rankLabel.text = rank;
    self.titleLabel.text = title;
    self.subtitleLabel.text = subtitle ?: @"";
    self.valueLabel.text = value ?: @"";
    [self setNeedsLayout];
}

@end

@interface ILBarCell : UITableViewCell
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UIView *barBg;
@property (nonatomic, strong) UIView *barFill;
@property (nonatomic, strong) UILabel *valueLabel;
@property (nonatomic, assign) CGFloat fraction;
- (void)configureWithName:(NSString *)name value:(NSInteger)value max:(NSInteger)max;
@end

@implementation ILBarCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _nameLabel = [[UILabel alloc] init];
        _nameLabel.font = [ILTheme regularFont:12];
        _nameLabel.textColor = [ILTheme secondaryText];
        [self.contentView addSubview:_nameLabel];
        _barBg = [[UIView alloc] init];
        _barBg.backgroundColor = [ILTheme chipBackgroundColor];
        _barBg.layer.cornerRadius = 5;
        _barBg.clipsToBounds = YES;
        [self.contentView addSubview:_barBg];
        _barFill = [[UIView alloc] init];
        _barFill.backgroundColor = [ILTheme accentColor];
        _barFill.layer.cornerRadius = 5;
        [_barBg addSubview:_barFill];
        _valueLabel = [[UILabel alloc] init];
        _valueLabel.font = [ILTheme regularFont:12];
        _valueLabel.textColor = [ILTheme secondaryText];
        _valueLabel.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_valueLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, h = self.contentView.bounds.size.height;
    self.nameLabel.frame = CGRectMake(16, 0, 78, h);
    CGFloat vw = 40;
    self.valueLabel.frame = CGRectMake(w - 12 - vw, 0, vw, h);
    CGFloat bx = 16 + 78 + 8;
    CGFloat bw = w - bx - vw - 20;
    if (bw < 10) bw = 10;
    self.barBg.frame = CGRectMake(bx, (h - 10) / 2.0, bw, 10);
    CGFloat fillW = bw * self.fraction;
    self.barFill.frame = CGRectMake(0, 0, fillW, 10);
}

- (void)configureWithName:(NSString *)name value:(NSInteger)value max:(NSInteger)max {
    self.backgroundColor = [ILTheme cellBackground];
    self.nameLabel.text = name;
    self.valueLabel.text = [NSString stringWithFormat:@"%ld", (long)value];
    self.barFill.hidden = value <= 0;
    self.fraction = max > 0 ? (CGFloat)value / (CGFloat)max : 0.0;
    self.barFill.backgroundColor = [ILTheme accentColor];
    [self setNeedsLayout];
}

@end

@interface StatisticsViewController ()
@property (nonatomic, strong) NSArray<NSDictionary *> *topTracks;
@property (nonatomic, strong) NSArray<NSDictionary *> *topArtists;
@property (nonatomic, strong) NSArray<NSNumber *> *days;
@property (nonatomic, strong) NSArray<NSNumber *> *hours;
@property (nonatomic, strong) NSArray<NSString *> *dayLabels;
@property (nonatomic, assign) NSInteger maxDay;
@property (nonatomic, assign) NSInteger maxHour;
@property (nonatomic, assign) BOOL hasData;
@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) UILabel *timeValue, *timeCaption, *playsValue, *playsCaption, *tracksValue, *tracksCaption;
@property (nonatomic, strong) UILabel *emptyLabel;
@end

@implementation StatisticsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = ILTR(@"Статистика");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.backgroundColor = [ILTheme background];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    [self.tableView registerClass:[ILStatRowCell class] forCellReuseIdentifier:@"StatCell"];
    [self.tableView registerClass:[ILBarCell class] forCellReuseIdentifier:@"BarCell"];

    self.headerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 106)];
    self.headerView.backgroundColor = [ILTheme background];
    self.timeValue = [self addColumnValue];
    self.timeCaption = [self addColumnCaption:ILTR(@"время в музыке")];
    self.playsValue = [self addColumnValue];
    self.playsCaption = [self addColumnCaption:ILTR(@"прослушиваний")];
    self.tracksValue = [self addColumnValue];
    self.tracksCaption = [self addColumnCaption:ILTR(@"треков")];
    self.tableView.tableHeaderView = self.headerView;

    UIView *bg = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 300)];
    self.emptyLabel = [[UILabel alloc] initWithFrame:CGRectMake(28, 80, 264, 90)];
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.font = [ILTheme regularFont:15];
    self.emptyLabel.textColor = [ILTheme secondaryText];
    self.emptyLabel.text = ILTR(@"Статистика появится после первых прослушиваний.\nСлушай музыку — и всё посчитается.");
    self.emptyLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [bg addSubview:self.emptyLabel];
    self.tableView.backgroundView = bg;
}

- (UILabel *)addColumnValue {
    UILabel *l = [[UILabel alloc] init];
    l.font = [ILTheme boldFont:22];
    l.textColor = [ILTheme textColor];
    l.textAlignment = NSTextAlignmentCenter;
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.6;
    [self.headerView addSubview:l];
    return l;
}

- (UILabel *)addColumnCaption:(NSString *)text {
    UILabel *l = [[UILabel alloc] init];
    l.font = [ILTheme regularFont:11];
    l.textColor = [ILTheme secondaryText];
    l.textAlignment = NSTextAlignmentCenter;
    l.text = text;
    [self.headerView addSubview:l];
    return l;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.tableView.bounds.size.width;
    if (w < 10) w = 320;
    CGRect f = self.headerView.frame;
    f.size.width = w;
    self.headerView.frame = f;
    if (fabs(self.tableView.tableHeaderView.frame.size.width - w) > 0.5 && self.tableView.tableHeaderView == self.headerView) {
        self.tableView.tableHeaderView = self.headerView;
    }
    CGFloat cw = w / 3.0;
    NSArray *vals = @[self.timeValue, self.playsValue, self.tracksValue];
    NSArray *caps = @[self.timeCaption, self.playsCaption, self.tracksCaption];
    for (NSInteger i = 0; i < 3; i++) {
        UILabel *v = vals[i], *c = caps[i];
        v.frame = CGRectMake(cw * i + 8, 30, cw - 16, 28);
        c.frame = CGRectMake(cw * i + 4, 60, cw - 8, 16);
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadStats];
}

- (NSString *)longDuration:(NSTimeInterval)seconds {
    NSInteger s = (NSInteger)seconds;
    if (s < 60) return [NSString stringWithFormat:ILTR(@"%ld сек"), (long)s];
    NSInteger m = s / 60;
    if (m < 60) return [NSString stringWithFormat:ILTR(@"%ld мин"), (long)m];
    return [NSString stringWithFormat:ILTR(@"%ld ч %02ld мин"), (long)(m / 60), (long)(m % 60)];
}

- (void)reloadStats {
    ILStats *st = [ILStats shared];
    self.topTracks = [st topTracksByTime:10];
    self.topArtists = [st topArtistsByTime:10];
    NSInteger daysCount = 14;
    self.days = [st playsByDayForLastDays:daysCount];
    self.hours = [st playsByHour];
    self.maxDay = 0; self.maxHour = 0;
    for (NSNumber *n in self.days) if (n.integerValue > self.maxDay) self.maxDay = n.integerValue;
    for (NSNumber *n in self.hours) if (n.integerValue > self.maxHour) self.maxHour = n.integerValue;
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.locale = [NSLocale localeWithLocaleIdentifier:@"ru_RU"];
    df.dateFormat = @"dd.MM";
    NSMutableArray *labels = [NSMutableArray array];
    NSCalendar *cal = [NSCalendar currentCalendar];
    for (NSInteger i = daysCount - 1; i >= 0; i--) {
        NSDate *d = [cal dateByAddingUnit:NSCalendarUnitDay value:-i toDate:[NSDate date] options:0];
        [labels addObject:[df stringFromDate:d]];
    }
    self.dayLabels = labels;
    self.timeValue.text = [self longDuration:[st totalListeningTime]];
    self.playsValue.text = [NSString stringWithFormat:@"%ld", (long)[st totalPlays]];
    self.tracksValue.text = [NSString stringWithFormat:@"%ld", (long)[st uniqueTracksCount]];
    self.hasData = [st totalPlays] > 0;
    self.tableView.backgroundView.hidden = self.hasData;
    [self.tableView reloadData];
}

- (NSString *)shortValue:(NSInteger)plays seconds:(NSTimeInterval)sec {
    NSInteger s = (NSInteger)sec;
    NSString *dur = s >= 60 ? [NSString stringWithFormat:@"%ld:%02ld", (long)(s / 60), (long)(s % 60)] : [NSString stringWithFormat:ILTR(@"%ldс"), (long)s];
    return [NSString stringWithFormat:@"%ld× · %@", (long)plays, dur];
}

- (BOOL)tracksSection { return self.topTracks.count > 0; }
- (BOOL)artistsSection { return self.topArtists.count > 0; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    if (!self.hasData) return 0;
    return 4;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return (NSInteger)self.topTracks.count;
    if (section == 1) return (NSInteger)self.topArtists.count;
    if (section == 2) return (NSInteger)self.days.count;
    return (NSInteger)self.hours.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return ILTR(@"Топ треков");
    if (section == 1) return ILTR(@"Топ исполнителей");
    if (section == 2) return ILTR(@"По дням (2 недели)");
    return ILTR(@"По часам суток");
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 36;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section >= 2 ? 26 : 56;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0 || indexPath.section == 1) {
        ILStatRowCell *cell = [tableView dequeueReusableCellWithIdentifier:@"StatCell" forIndexPath:indexPath];
        if (indexPath.section == 0) {
            NSDictionary *row = self.topTracks[indexPath.row];
            ILTrack *t = row[@"track"];
            [cell configureWithRank:[NSString stringWithFormat:@"%ld", (long)(indexPath.row + 1)]
                              title:t.title
                           subtitle:t.artist
                              value:[self shortValue:[row[@"plays"] integerValue] seconds:[row[@"seconds"] doubleValue]]];
        } else {
            NSDictionary *row = self.topArtists[indexPath.row];
            [cell configureWithRank:[NSString stringWithFormat:@"%ld", (long)(indexPath.row + 1)]
                              title:row[@"artist"] ?: @""
                           subtitle:ILTR(@"исполнитель")
                              value:[self shortValue:[row[@"plays"] integerValue] seconds:[row[@"seconds"] doubleValue]]];
        }
        return cell;
    }
    ILBarCell *cell = [tableView dequeueReusableCellWithIdentifier:@"BarCell" forIndexPath:indexPath];
    if (indexPath.section == 2) {
        NSInteger v = self.days[indexPath.row].integerValue;
        [cell configureWithName:self.dayLabels[indexPath.row] value:v max:self.maxDay];
    } else {
        NSInteger v = self.hours[indexPath.row].integerValue;
        [cell configureWithName:[NSString stringWithFormat:@"%02ld:00", (long)indexPath.row] value:v max:self.maxHour];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 0) return;
    NSMutableArray<ILTrack *> *tracks = [NSMutableArray array];
    for (NSDictionary *row in self.topTracks) {
        ILTrack *t = row[@"track"];
        if (t) [tracks addObject:t];
    }
    if (indexPath.row < (NSInteger)tracks.count) {
        [[ILPlayer shared] playTracks:tracks startIndex:indexPath.row];
    }
}

@end
