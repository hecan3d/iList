#import "Stats.h"
#import "Theme.h"

@interface ILStats () {
    NSMutableDictionary<NSString *, NSNumber *> *_counts;
    NSMutableDictionary<NSString *, NSNumber *> *_lastPlayed;
    NSMutableDictionary<NSString *, NSNumber *> *_times;
    NSMutableDictionary<NSString *, NSDictionary *> *_meta;
    NSMutableArray<NSDictionary *> *_events;
    NSMutableArray<NSString *> *_searchHistory;
    BOOL _dirty;
}
@end

@implementation ILStats

+ (instancetype)shared {
    static ILStats *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [ILStats new]; [inst load]; });
    return inst;
}

- (void)load {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSData *data = [d objectForKey:@"il_stats"];
    NSDictionary *root = nil;
    if ([data isKindOfClass:[NSData class]] && data.length) {
        id j = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
        if ([j isKindOfClass:[NSDictionary class]]) root = j;
    }
    _counts = [NSMutableDictionary dictionaryWithDictionary:root[@"counts"] ?: @{}];
    _lastPlayed = [NSMutableDictionary dictionaryWithDictionary:root[@"last"] ?: @{}];
    _times = [NSMutableDictionary dictionaryWithDictionary:root[@"times"] ?: @{}];
    _meta = [NSMutableDictionary dictionaryWithDictionary:root[@"meta"] ?: @{}];
    _events = [NSMutableArray arrayWithArray:root[@"events"] ?: @[]];
    _searchHistory = [NSMutableArray arrayWithArray:[d arrayForKey:@"il_search_history"] ?: @[]];
    _dirty = NO;
}

- (void)flush {
    if (!_dirty) return;
    _dirty = NO;
    NSDictionary *root = @{@"counts": _counts ?: @{}, @"last": _lastPlayed ?: @{}, @"times": _times ?: @{},
                           @"meta": _meta ?: @{}, @"events": _events ?: @[]};
    NSData *data = [NSJSONSerialization dataWithJSONObject:root options:0 error:NULL];
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    if (data) [d setObject:data forKey:@"il_stats"];
    [d setObject:[_searchHistory copy] forKey:@"il_search_history"];
    [d synchronize];
}

- (void)recordPlayStartForTrack:(ILTrack *)track {
    if (track.videoId.length != 11) return;
    NSString *vid = track.videoId;
    _counts[vid] = @([_counts[vid] integerValue] + 1);
    _lastPlayed[vid] = @([[NSDate date] timeIntervalSince1970]);
    _meta[vid] = [track toDict];
    [_events addObject:@{@"v": vid, @"t": @([[NSDate date] timeIntervalSince1970])}];
    if (_events.count > 3000) [_events removeObjectsInRange:NSMakeRange(0, _events.count - 3000)];
    _dirty = YES;
}

- (void)addListeningTime:(NSTimeInterval)seconds forTrack:(ILTrack *)track {
    if (track.videoId.length != 11 || seconds <= 0) return;
    NSString *vid = track.videoId;
    _times[vid] = @([_times[vid] doubleValue] + seconds);
    if (!_meta[vid]) _meta[vid] = [track toDict];
    _dirty = YES;
}

- (NSInteger)playCountForVideo:(NSString *)vid { return vid ? [_counts[vid] integerValue] : 0; }
- (NSTimeInterval)lastPlayedForVideo:(NSString *)vid { return vid ? [_lastPlayed[vid] doubleValue] : 0; }
- (NSTimeInterval)listeningTimeForVideo:(NSString *)vid { return vid ? [_times[vid] doubleValue] : 0; }

- (ILTrack *)trackMetaForVideo:(NSString *)vid {
    NSDictionary *m = vid ? _meta[vid] : nil;
    return [m isKindOfClass:[NSDictionary class]] ? [ILTrack fromDict:m] : nil;
}

- (NSArray<ILTrack *> *)historyTracks {
    NSMutableArray *out = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSDictionary *e in [_events reverseObjectEnumerator]) {
        NSString *vid = e[@"v"];
        if (![vid isKindOfClass:[NSString class]] || [seen containsObject:vid]) continue;
        NSDictionary *m = _meta[vid];
        if (![m isKindOfClass:[NSDictionary class]]) continue;
        [seen addObject:vid];
        [out addObject:[ILTrack fromDict:m]];
        if (out.count >= 300) break;
    }
    return out;
}

- (void)clearHistory {
    [_events removeAllObjects];
    _dirty = YES;
    [self flush];
}

- (NSInteger)totalPlays {
    NSInteger t = 0;
    for (NSNumber *n in _counts.allValues) t += n.integerValue;
    return t;
}

- (NSInteger)uniqueTracksCount { return (NSInteger)_meta.count; }

- (NSTimeInterval)totalListeningTime {
    double t = 0;
    for (NSNumber *n in _times.allValues) t += n.doubleValue;
    return t;
}

- (NSArray<NSDictionary *> *)topTracksByTime:(NSInteger)limit {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSString *vid in _times) {
        NSDictionary *m = _meta[vid];
        if (![m isKindOfClass:[NSDictionary class]]) continue;
        double sec = [_times[vid] doubleValue];
        NSInteger plays = [_counts[vid] integerValue];
        if (sec <= 0 && plays <= 0) continue;
        [rows addObject:@{@"track": [ILTrack fromDict:m], @"seconds": @(sec), @"plays": @(plays)}];
    }
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"seconds"] compare:a[@"seconds"]];
    }];
    if ((NSInteger)rows.count > limit) [rows removeObjectsInRange:NSMakeRange(limit, rows.count - limit)];
    return rows;
}

- (NSArray<NSDictionary *> *)topArtistsByTime:(NSInteger)limit {
    NSMutableDictionary<NSString *, NSMutableDictionary *> *agg = [NSMutableDictionary dictionary];
    for (NSString *vid in _times) {
        NSDictionary *m = _meta[vid];
        if (![m isKindOfClass:[NSDictionary class]]) continue;
        NSString *artist = m[@"artist"] ?: @"";
        NSArray *parts = [artist componentsSeparatedByString:@" · "];
        artist = parts.firstObject ?: artist;
        if (artist.length == 0) continue;
        NSMutableDictionary *a = agg[artist];
        if (!a) { a = [NSMutableDictionary dictionaryWithDictionary:@{@"artist": artist, @"seconds": @0.0, @"plays": @0}]; agg[artist] = a; }
        a[@"seconds"] = @([a[@"seconds"] doubleValue] + [_times[vid] doubleValue]);
        a[@"plays"] = @([a[@"plays"] integerValue] + [_counts[vid] integerValue]);
    }
    NSMutableArray *rows = [[agg allValues] mutableCopy];
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"seconds"] compare:a[@"seconds"]];
    }];
    if ((NSInteger)rows.count > limit) [rows removeObjectsInRange:NSMakeRange(limit, rows.count - limit)];
    return rows;
}

- (NSArray<NSNumber *> *)playsByDayForLastDays:(NSInteger)days {
    NSMutableArray<NSNumber *> *out = [NSMutableArray array];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *now = [NSDate date];
    for (NSInteger i = days - 1; i >= 0; i--) {
        NSDate *day = [cal dateByAddingUnit:NSCalendarUnitDay value:-i toDate:now options:0];
        NSDate *start = [cal startOfDayForDate:day];
        NSDate *end = [cal dateByAddingUnit:NSCalendarUnitDay value:1 toDate:start options:0];
        NSTimeInterval s = start.timeIntervalSince1970, e = end.timeIntervalSince1970;
        NSInteger c = 0;
        for (NSDictionary *ev in _events) {
            NSTimeInterval t = [ev[@"t"] doubleValue];
            if (t >= s && t < e) c++;
        }
        [out addObject:@(c)];
    }
    return out;
}

- (NSArray<NSNumber *> *)playsByHour {
    NSMutableArray<NSNumber *> *out = [NSMutableArray array];
    for (int i = 0; i < 24; i++) [out addObject:@0];
    NSCalendar *cal = [NSCalendar currentCalendar];
    for (NSDictionary *ev in _events) {
        NSTimeInterval t = [ev[@"t"] doubleValue];
        NSDate *d = [NSDate dateWithTimeIntervalSince1970:t];
        NSInteger h = [cal component:NSCalendarUnitHour fromDate:d];
        if (h >= 0 && h < 24) out[h] = @(out[h].integerValue + 1);
    }
    return out;
}

- (NSArray<NSString *> *)searchHistory { return [_searchHistory copy]; }

- (void)addSearchQuery:(NSString *)q {
    NSString *t = [q stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (t.length == 0) return;
    [_searchHistory removeObject:t];
    [_searchHistory insertObject:t atIndex:0];
    if (_searchHistory.count > 25) [_searchHistory removeLastObject];
    _dirty = YES;
    [self flush];
}

- (void)clearSearchHistory {
    [_searchHistory removeAllObjects];
    _dirty = YES;
    [self flush];
}

@end
