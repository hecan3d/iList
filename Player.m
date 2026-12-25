#import "Player.h"
#import "InnerTube.h"
#import "Artwork.h"
#import "Log.h"
#import "Stats.h"
#import "Scrobble.h"
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <UIKit/UIKit.h>
#import "Localization.h"

NSString *const ILPlayerStateChangedNotification = @"ILPlayerStateChangedNotification";
NSString *const ILPlayerProgressNotification = @"ILPlayerProgressNotification";
NSString *const ILPlayerErrorNotification = @"ILPlayerErrorNotification";
NSString *const ILDownloadsChangedNotification = @"ILDownloadsChangedNotification";

// YouTube-аудио (itag 140) — фрагментированный MP4: в moov уже стоит полная длительность,
// и AVFoundation на iOS 12 складывает её с длительностью фрагментов (×2, вторая половина — тишина).
// Обнуляем duration в mvhd/tkhd/mdhd у фрагментированных файлов — тогда длительность считается по фрагментам.
static uint32_t ILBE32(const uint8_t *p) {
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | p[3];
}

static void ILPatchDurationBoxes(uint8_t *b, uint64_t start, uint64_t end, BOOL *changed) {
    uint64_t p = start;
    while (p + 8 <= end) {
        uint32_t sz = ILBE32(b + p);
        if (sz < 8 || p + sz > end) break;
        const char *typ = (const char *)(b + p + 4);
        uint8_t ver = b[p + 8];
        if (!memcmp(typ, "mvhd", 4) || !memcmp(typ, "tkhd", 4) || !memcmp(typ, "mdhd", 4)) {
            uint64_t dlen = (ver == 1) ? 8 : 4;
            uint64_t off;
            if (!memcmp(typ, "mvhd", 4)) off = (ver == 1) ? (p + 8 + 24) : (p + 8 + 16);
            else if (!memcmp(typ, "tkhd", 4)) off = (ver == 1) ? (p + 8 + 28) : (p + 8 + 20);
            else off = (ver == 1) ? (p + 8 + 24) : (p + 8 + 16);
            if (off + dlen <= end) {
                for (uint64_t i = 0; i < dlen; i++) if (b[off + i]) *changed = YES;
                memset(b + off, 0, (size_t)dlen);
            }
        } else if (!memcmp(typ, "trak", 4) || !memcmp(typ, "mdia", 4) || !memcmp(typ, "minf", 4) || !memcmp(typ, "stbl", 4) || !memcmp(typ, "edts", 4)) {
            ILPatchDurationBoxes(b, p + 8, p + sz, changed);
        }
        p += sz;
    }
}

static void ILFixM4ADuration(NSString *path) {
    if (path.length == 0) return;
    NSData *orig = [NSData dataWithContentsOfFile:path];
    if (orig.length < 32) return;
    NSMutableData *data = [orig mutableCopy];
    uint8_t *b = data.mutableBytes;
    uint64_t len = data.length;
    uint64_t off = 0, moovStart = 0, moovSize = 0;
    BOOL fragmented = NO;
    while (off + 8 <= len) {
        uint64_t size = ILBE32(b + off);
        const char *typ = (const char *)(b + off + 4);
        if (size == 1) {
            if (off + 16 > len) break;
            size = ((uint64_t)ILBE32(b + off + 8) << 32) | ILBE32(b + off + 12);
        } else if (size == 0) {
            size = len - off;
        }
        if (size < 8 || off + size > len) break;
        if (!memcmp(typ, "moof", 4)) fragmented = YES;
        else if (!memcmp(typ, "moov", 4)) { moovStart = off; moovSize = size; }
        off += size;
    }
    if (!fragmented || moovStart == 0) return;
    BOOL changed = NO;
    ILPatchDurationBoxes(b, moovStart + 8, moovStart + moovSize, &changed);
    if (changed) [data writeToFile:path atomically:YES];
}

@interface ILPlayer () {
    AVPlayer *_player;
    id _timeObserver;
    NSMutableArray<ILTrack *> *_queue;
    NSInteger _index;
    NSInteger _loadGeneration;
    BOOL _loading;
    BOOL _playing;
    BOOL _didRetry;
    BOOL _resumeAfterInterruption;
    BOOL _observingItem;
    NSTimeInterval _resumeTime;
    NSTimeInterval _pendingDuration;
    NSTimeInterval _lastNowPlayingUpdate;
    NSString *_artworkVideoId;
    UIImage *_artworkImage;
    BOOL _shuffle;
    NSInteger _repeatMode;
    NSTimer *_sleepTimer;
    NSDate *_sleepFireDate;
    NSURLSession *_downloadSession;
    NSURLSessionDataTask *_downloadTask;
    NSString *_sessionTrackVideoId;
    BOOL _sessionPlayed;
    BOOL _scrobbledCurrent;
    BOOL _nowPlayingSent;
    NSTimeInterval _sessionListened;
    NSTimeInterval _statsFlushCounter;
    NSTimeInterval _saveCounter;
}
@end

@implementation ILPlayer

+ (instancetype)shared {
    static ILPlayer *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [ILPlayer new]; });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _queue = [NSMutableArray array];
        _player = [[AVPlayer alloc] init];
        _player.automaticallyWaitsToMinimizeStalling = YES;
        [self addPlayerObservers];
        [self setupAudioSession];
        [self setupRemoteCommands];
        [self addSessionObservers];
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(savePlaybackState) name:UIApplicationDidEnterBackgroundNotification object:nil];
        [nc addObserver:self selector:@selector(savePlaybackState) name:UIApplicationWillTerminateNotification object:nil];
    }
    return self;
}

#pragma mark - Audio session

- (void)setupAudioSession {
    NSError *err = nil;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault options:0 error:&err];
    [session setActive:YES error:&err];
}

- (void)addSessionObservers {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(onInterruption:) name:AVAudioSessionInterruptionNotification object:nil];
    [nc addObserver:self selector:@selector(onRouteChange:) name:AVAudioSessionRouteChangeNotification object:nil];
}

- (void)onInterruption:(NSNotification *)note {
    NSDictionary *u = note.userInfo;
    AVAudioSessionInterruptionType type = [u[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue];
    if (type == AVAudioSessionInterruptionTypeBegan) {
        _resumeAfterInterruption = (_playing || _loading);
        [_player pause];
        _playing = NO;
        [self notifyState];
        [self updateNowPlaying];
    } else if (type == AVAudioSessionInterruptionTypeEnded) {
        AVAudioSessionInterruptionOptions opts = [u[AVAudioSessionInterruptionOptionKey] unsignedIntegerValue];
        [[AVAudioSession sharedInstance] setActive:YES error:NULL];
        if (_resumeAfterInterruption && (opts & AVAudioSessionInterruptionOptionShouldResume)) {
            _resumeAfterInterruption = NO;
            [self resume];
        }
    }
}

- (void)onRouteChange:(NSNotification *)note {
    AVAudioSessionRouteChangeReason reason = [note.userInfo[AVAudioSessionRouteChangeReasonKey] unsignedIntegerValue];
    if (reason == AVAudioSessionRouteChangeReasonOldDeviceUnavailable) {
        ILLog(@"player: headphones unplugged, pause");
        [self pause];
    }
}

#pragma mark - Player observers

- (void)addPlayerObservers {
    __weak ILPlayer *weak = self;
    _timeObserver = [_player addPeriodicTimeObserverForInterval:CMTimeMakeWithSeconds(0.5, 600) queue:dispatch_get_main_queue() usingBlock:^(CMTime time) {
        ILPlayer *s = weak;
        if (!s) return;
        [[NSNotificationCenter defaultCenter] postNotificationName:ILPlayerProgressNotification object:nil];
        if (s->_playing && s->_sessionPlayed) {
            ILTrack *tr = [s currentTrack];
            if (tr) {
                s->_sessionListened += 0.5;
                [[ILStats shared] addListeningTime:0.5 forTrack:tr];
                s->_statsFlushCounter += 0.5;
                if (s->_statsFlushCounter >= 10.0) {
                    s->_statsFlushCounter = 0;
                    [[ILStats shared] flush];
                }
                s->_saveCounter += 0.5;
                if (s->_saveCounter >= 5.0) {
                    s->_saveCounter = 0;
                    [s savePlaybackState];
                }
            }
        }
        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
        if (now - s->_lastNowPlayingUpdate >= 1.0 && s->_playing) {
            s->_lastNowPlayingUpdate = now;
            [s updateNowPlaying];
        }
    }];
    [_player addObserver:self forKeyPath:@"timeControlStatus" options:NSKeyValueObservingOptionNew context:NULL];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(onItemEnd:) name:AVPlayerItemDidPlayToEndTimeNotification object:nil];
    [nc addObserver:self selector:@selector(onItemFailed:) name:AVPlayerItemFailedToPlayToEndTimeNotification object:nil];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if ([keyPath isEqualToString:@"timeControlStatus"]) {
        AVPlayerTimeControlStatus st = _player.timeControlStatus;
        BOOL newLoading = NO;
        BOOL newPlaying = _playing;
        if (st == AVPlayerTimeControlStatusPlaying) {
            newLoading = NO;
            newPlaying = YES;
            _didRetry = NO;
            [self onPlaybackStartedIfNeeded];
        } else if (st == AVPlayerTimeControlStatusWaitingToPlayAtSpecifiedRate) {
            newLoading = YES;
            newPlaying = NO;
        } else {
            if (!_loading) {
                newLoading = NO;
                newPlaying = NO;
            } else {
                newLoading = YES;
                newPlaying = NO;
            }
        }
        if (newLoading != _loading || newPlaying != _playing) {
            _loading = newLoading;
            _playing = newPlaying;
            [self notifyState];
            [self updateNowPlaying];
        }
    } else if ([keyPath isEqualToString:@"status"]) {
        if ([object isKindOfClass:[AVPlayerItem class]]) {
            AVPlayerItem *item = object;
            if (item != _player.currentItem) return;
            if (item.status == AVPlayerItemStatusFailed) {
                ILLog(@"player: item failed: %@", item.error.localizedDescription);
                [self handlePlaybackFailure];
            }
        }
    }
}

- (void)onItemEnd:(NSNotification *)note {
    if (note.object != _player.currentItem) return;
    [self scrobbleIfNeeded];
    if (_repeatMode == 2) {
        _didRetry = NO;
        __weak ILPlayer *weak = self;
        [_player seekToTime:kCMTimeZero toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL finished) {
            ILPlayer *s = weak;
            if (s) {
                s->_sessionPlayed = NO;
                s->_scrobbledCurrent = NO;
                s->_nowPlayingSent = NO;
                s->_sessionListened = 0;
                [s onPlaybackStartedIfNeeded];
                [s->_player play];
                s->_playing = YES;
                [s notifyState];
            }
        }];
        return;
    }
    NSInteger n = (NSInteger)_queue.count;
    NSInteger nextIndex = -1;
    if (_shuffle && n > 1) {
        do { nextIndex = (NSInteger)arc4random_uniform((uint32_t)n); } while (nextIndex == _index);
    } else if (_index + 1 < n) {
        nextIndex = _index + 1;
    } else if (_repeatMode == 1 && n > 0) {
        nextIndex = 0;
    }
    if (nextIndex >= 0) {
        _index = nextIndex;
        [self loadCurrentTrackWithResumeTime:0.0 resetRetry:YES];
    } else {
        [_player pause];
        _playing = NO;
        _loading = NO;
        _sessionTrackVideoId = nil;
        _sessionPlayed = NO;
        _scrobbledCurrent = NO;
        _nowPlayingSent = NO;
        _sessionListened = 0;
        _resumeTime = 0;
        [self notifyState];
        [self updateNowPlaying];
        [self savePlaybackState];
    }
}

- (void)onItemFailed:(NSNotification *)note {
    if (note.object != _player.currentItem) return;
    ILLog(@"player: item failed to play to end: %@", note.userInfo[AVPlayerItemFailedToPlayToEndTimeErrorKey]);
    [self handlePlaybackFailure];
}

- (void)handlePlaybackFailure {
    ILTrack *track = self.currentTrack;
    if (!track) return;
    NSTimeInterval pos = [self currentTime];
    if (!_didRetry) {
        _didRetry = YES;
        ILLog(@"player: retry track %@ from %.1f", track.videoId, pos);
        [[ILInnerTube shared] invalidateCachedStreamForVideo:track.videoId];
        [self loadCurrentTrackWithResumeTime:pos resetRetry:NO];
        return;
    }
    _loading = NO;
    _playing = NO;
    self.lastError = ILTR(@"Ошибка воспроизведения");
    ILLog(@"player: playback failed for %@: %@", track.videoId, self.lastError);
    [self notifyState];
    [[NSNotificationCenter defaultCenter] postNotificationName:ILPlayerErrorNotification object:nil userInfo:@{@"message": ILTR(@"Ошибка воспроизведения")}];
}

#pragma mark - State

- (ILTrack *)currentTrack {
    if (_index >= 0 && _index < (NSInteger)_queue.count) return _queue[_index];
    return nil;
}
- (NSArray<ILTrack *> *)queue { return [_queue copy]; }
- (NSInteger)currentIndex { return _index; }
- (BOOL)isPlaying { return _playing; }
- (BOOL)isLoading { return _loading; }
- (BOOL)shuffleEnabled { return _shuffle; }
- (NSInteger)repeatMode { return _repeatMode; }

- (NSTimeInterval)currentTime {
    if (!_player.currentItem) return _resumeTime;
    NSTimeInterval t = CMTimeGetSeconds(_player.currentTime);
    return (isnan(t) || t < 0) ? 0 : t;
}

- (NSTimeInterval)duration {
    if (!_player.currentItem) return _pendingDuration;
    NSTimeInterval d = CMTimeGetSeconds(_player.currentItem.duration);
    if (isnan(d) || d <= 0) return _pendingDuration;
    return d;
}

- (void)notifyState {
    [[NSNotificationCenter defaultCenter] postNotificationName:ILPlayerStateChangedNotification object:nil];
}

- (void)onPlaybackStartedIfNeeded {
    ILTrack *t = self.currentTrack;
    if (!t) return;
    if (_player.currentItem) {
        ILLog(@"player: started %@ metaDur=%ld itemDur=%.1f", t.videoId, (long)t.duration, CMTimeGetSeconds(_player.currentItem.duration));
    }
    if (!_sessionPlayed) {
        _sessionPlayed = YES;
        [[ILStats shared] recordPlayStartForTrack:t];
    }
    if (!_nowPlayingSent) {
        _nowPlayingSent = YES;
        [ILScrobble nowPlayingTrack:t];
    }
}

- (void)scrobbleIfNeeded {
    ILTrack *t = self.currentTrack;
    if (!t) return;
    if (!_scrobbledCurrent && _sessionPlayed) {
        NSTimeInterval dur = t.duration > 0 ? (NSTimeInterval)t.duration : 0;
        NSTimeInterval threshold = dur > 0 ? MIN(30.0, dur * 0.5) : 30.0;
        if (threshold < 5.0) threshold = 5.0;
        if (_sessionListened >= threshold) {
            _scrobbledCurrent = YES;
            [ILScrobble scrobbleTrack:t];
        }
    }
    [[ILStats shared] flush];
}

#pragma mark - Playback state persistence

- (void)savePlaybackState {
    ILTrack *t = self.currentTrack;
    if (!t || _queue.count == 0) return;
    const NSInteger limit = 1000;
    NSInteger start = 0;
    if ((NSInteger)_queue.count > limit) {
        start = MAX(0, _index - 200);
        NSInteger end = MIN((NSInteger)_queue.count, start + limit);
        start = MAX(0, end - limit);
    }
    NSMutableArray *q = [NSMutableArray array];
    for (NSInteger i = start; i < (NSInteger)_queue.count && (NSInteger)q.count < limit; i++) {
        [q addObject:[_queue[i] toDict]];
    }
    NSTimeInterval pos = [self currentTime];
    if (isnan(pos) || pos < 0) pos = 0;
    NSDictionary *state = @{@"queue": q, @"index": @(_index - start), @"position": @(pos),
                            @"shuffle": @(_shuffle), @"repeat": @(_repeatMode),
                            @"savedAt": @([[NSDate date] timeIntervalSince1970])};
    NSData *data = [NSJSONSerialization dataWithJSONObject:state options:0 error:NULL];
    if (data) {
        [[NSUserDefaults standardUserDefaults] setObject:data forKey:@"il_playback_state"];
    }
}

- (void)restorePlaybackState {
    NSData *data = [[NSUserDefaults standardUserDefaults] objectForKey:@"il_playback_state"];
    if (![data isKindOfClass:[NSData class]] || data.length == 0) return;
    id j = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![j isKindOfClass:[NSDictionary class]]) return;
    NSArray *q = j[@"queue"];
    if (![q isKindOfClass:[NSArray class]] || q.count == 0) return;
    NSMutableArray *tracks = [NSMutableArray array];
    for (NSDictionary *d in q) {
        if (![d isKindOfClass:[NSDictionary class]]) continue;
        ILTrack *t = [ILTrack fromDict:d];
        if (t.videoId.length == 11) [tracks addObject:t];
    }
    if (tracks.count == 0) return;
    NSInteger idx = [j[@"index"] integerValue];
    if (idx < 0 || idx >= (NSInteger)tracks.count) idx = 0;
    _queue = tracks;
    _index = idx;
    _shuffle = [j[@"shuffle"] boolValue];
    _repeatMode = [j[@"repeat"] integerValue] % 3;
    _resumeTime = [j[@"position"] doubleValue];
    if (isnan(_resumeTime) || _resumeTime < 0) _resumeTime = 0;
    ILTrack *t = _queue[_index];
    if (t.duration > 0 && _resumeTime > t.duration - 1.0) _resumeTime = 0;
    _pendingDuration = t.duration;
    _loading = NO;
    _playing = NO;
    _sessionTrackVideoId = nil;
    _sessionPlayed = NO;
    _scrobbledCurrent = NO;
    _nowPlayingSent = NO;
    _sessionListened = 0;
    ILLog(@"player: restored state %@ at %.1fs queue=%lu idx=%ld shuffle=%d repeat=%ld",
          t.videoId, _resumeTime, (unsigned long)_queue.count, (long)_index, _shuffle, (long)_repeatMode);
    [self notifyState];
    [self updateNowPlaying];
}

#pragma mark - Cache / download

- (NSString *)audioCacheDir {
    NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
    NSString *dir = [dirs.firstObject stringByAppendingPathComponent:@"ilist_audio"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    return dir;
}

- (NSString *)localAudioPathForVideo:(NSString *)videoId {
    return [[self audioCacheDir] stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.m4a", videoId]];
}

- (NSString *)downloadsDir {
    NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *dir = [dirs.firstObject stringByAppendingPathComponent:@"ilist_downloads"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    return dir;
}

- (NSString *)downloadedAudioPathForVideo:(NSString *)videoId {
    return [[self downloadsDir] stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.m4a", videoId]];
}

- (NSString *)downloadedMetaPathForVideo:(NSString *)videoId {
    return [[self downloadsDir] stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.json", videoId]];
}

- (BOOL)isDownloadedVideo:(NSString *)videoId {
    if (videoId.length != 11) return NO;
    return [[NSFileManager defaultManager] fileExistsAtPath:[self downloadedAudioPathForVideo:videoId]];
}

- (NSArray<ILTrack *> *)downloadedTracks {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [self downloadsDir];
    NSArray *files = [fm contentsOfDirectoryAtPath:dir error:NULL] ?: @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *name in files) {
        if (![name.pathExtension isEqualToString:@"json"]) continue;
        NSData *d = [NSData dataWithContentsOfFile:[dir stringByAppendingPathComponent:name]];
        if (!d.length) continue;
        id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL];
        if (![j isKindOfClass:[NSDictionary class]]) continue;
        NSString *vid = j[@"videoId"];
        if (![vid isKindOfClass:[NSString class]] || ![self isDownloadedVideo:vid]) continue;
        [out addObject:[ILTrack fromDict:j]];
    }
    return out;
}

- (unsigned long long)downloadsSize {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [self downloadsDir];
    unsigned long long total = 0;
    for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:NULL] ?: @[]) {
        NSDictionary *a = [fm attributesOfItemAtPath:[dir stringByAppendingPathComponent:name] error:NULL];
        if (a) total += [a fileSize];
    }
    return total;
}

- (void)deleteDownloadForVideo:(NSString *)videoId {
    if (videoId.length != 11) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:[self downloadedAudioPathForVideo:videoId] error:NULL];
    [fm removeItemAtPath:[self downloadedMetaPathForVideo:videoId] error:NULL];
    [[NSNotificationCenter defaultCenter] postNotificationName:ILDownloadsChangedNotification object:nil];
}

- (void)clearDownloads {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [self downloadsDir];
    for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:NULL] ?: @[]) {
        [fm removeItemAtPath:[dir stringByAppendingPathComponent:name] error:NULL];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:ILDownloadsChangedNotification object:nil];
}

- (void)writeMetaForTrack:(ILTrack *)track dir:(NSString *)dir {
    if (!track || track.videoId.length != 11 || dir.length == 0) return;
    NSString *path = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.json", track.videoId]];
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:path]) {
        NSData *old = [NSData dataWithContentsOfFile:path];
        if (old.length > 0) return;
    }
    NSData *meta = [NSJSONSerialization dataWithJSONObject:[track toDict] options:0 error:NULL];
    if (meta) [meta writeToFile:path atomically:YES];
}

- (BOOL)isTrackCached:(NSString *)videoId {
    if (videoId.length != 11) return NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    return [fm fileExistsAtPath:[self localAudioPathForVideo:videoId]] || [fm fileExistsAtPath:[self downloadedAudioPathForVideo:videoId]];
}

- (NSArray<ILTrack *> *)cachedTracks {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray<ILTrack *> *out = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSMutableDictionary<NSString *, NSDate *> *dates = [NSMutableDictionary dictionary];
    for (NSString *dir in @[[self audioCacheDir], [self downloadsDir]]) {
        for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:NULL] ?: @[]) {
            if (![name.pathExtension isEqualToString:@"m4a"]) continue;
            NSString *vid = name.stringByDeletingPathExtension;
            if (vid.length != 11 || [seen containsObject:vid]) continue;
            NSString *audio = [dir stringByAppendingPathComponent:name];
            NSDictionary *attrs = [fm attributesOfItemAtPath:audio error:NULL];
            if (!attrs || [attrs fileSize] < 100000) continue;
            [seen addObject:vid];
            dates[vid] = attrs[NSFileModificationDate] ?: [NSDate distantPast];
            ILTrack *t = nil;
            NSString *metaPath = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.json", vid]];
            NSData *md = [NSData dataWithContentsOfFile:metaPath];
            if (md.length) {
                id j = [NSJSONSerialization JSONObjectWithData:md options:0 error:NULL];
                if ([j isKindOfClass:[NSDictionary class]]) t = [ILTrack fromDict:j];
            }
            if (!t) t = [[ILStats shared] trackMetaForVideo:vid];
            if (!t) t = [ILTrack trackWithVideoId:vid title:[NSString stringWithFormat:ILTR(@"Трек %@"), vid] artist:ILTR(@"Кэш") duration:0];
            [out addObject:t];
        }
    }
    [out sortUsingComparator:^NSComparisonResult(ILTrack *a, ILTrack *b) {
        NSDate *da = dates[a.videoId] ?: [NSDate distantPast];
        NSDate *db = dates[b.videoId] ?: [NSDate distantPast];
        return [db compare:da];
    }];
    return out;
}

- (unsigned long long)cacheSize {
    NSFileManager *fm = [NSFileManager defaultManager];
    unsigned long long total = 0;
    for (NSString *dir in @[[self audioCacheDir], [self downloadsDir]]) {
        for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:NULL] ?: @[]) {
            NSDictionary *a = [fm attributesOfItemAtPath:[dir stringByAppendingPathComponent:name] error:NULL];
            if (a) total += [a fileSize];
        }
    }
    return total;
}

- (void)deleteCachedVideo:(NSString *)videoId {
    if (videoId.length != 11) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *p in @[[self localAudioPathForVideo:videoId],
                          [[self audioCacheDir] stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.json", videoId]],
                          [self downloadedAudioPathForVideo:videoId],
                          [self downloadedMetaPathForVideo:videoId]]) {
        [fm removeItemAtPath:p error:NULL];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:ILDownloadsChangedNotification object:nil];
}

- (void)clearAllCache {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *dir in @[[self audioCacheDir], [self downloadsDir]]) {
        for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:NULL] ?: @[]) {
            [fm removeItemAtPath:[dir stringByAppendingPathComponent:name] error:NULL];
        }
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:ILDownloadsChangedNotification object:nil];
}

- (void)downloadTrack:(ILTrack *)track completion:(void (^)(BOOL ok, NSError *error))completion {
    if (!track || track.videoId.length != 11) {
        if (completion) completion(NO, [NSError errorWithDomain:@"iList" code:44 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Неверный трек")}]);
        return;
    }
    NSString *vid = track.videoId;
    NSString *audioPath = [self downloadedAudioPathForVideo:vid];
    if ([[NSFileManager defaultManager] fileExistsAtPath:audioPath]) {
        // обновим метаданные на всякий случай
        NSData *meta = [NSJSONSerialization dataWithJSONObject:[track toDict] options:0 error:NULL];
        if (meta) [meta writeToFile:[self downloadedMetaPathForVideo:vid] atomically:YES];
        if (completion) completion(YES, nil);
        return;
    }
    [[ILInnerTube shared] resolveAudioForVideo:vid completion:^(NSURL *url, NSString *userAgent, NSError *error) {
        if (!url) { if (completion) completion(NO, error); return; }
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
        req.timeoutInterval = 25;
        [req setValue:(userAgent ?: @"") forHTTPHeaderField:@"User-Agent"];
        [req setValue:@"bytes=0-" forHTTPHeaderField:@"Range"];
        if (!self->_downloadSession) {
            NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
            cfg.timeoutIntervalForRequest = 25;
            cfg.timeoutIntervalForResource = 180;
            cfg.HTTPShouldSetCookies = NO;
            cfg.HTTPCookieStorage = nil;
            cfg.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
            self->_downloadSession = [NSURLSession sessionWithConfiguration:cfg];
        }
        [[self->_downloadSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
            NSInteger status = [resp isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
            BOOL ok = (err == nil && data.length > 100000 && (status == 200 || status == 206));
            NSError *outErr = nil;
            if (ok) {
                ok = [data writeToFile:audioPath atomically:YES];
                if (ok) {
                    ILFixM4ADuration(audioPath);
                    NSData *meta = [NSJSONSerialization dataWithJSONObject:[track toDict] options:0 error:NULL];
                    if (meta) [meta writeToFile:[self downloadedMetaPathForVideo:vid] atomically:YES];
                } else {
                    outErr = [NSError errorWithDomain:@"iList" code:47 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Не удалось сохранить файл")}];
                }
            } else {
                NSInteger code = status > 0 ? status : 48;
                outErr = err ?: [NSError errorWithDomain:@"iList" code:code userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:ILTR(@"Ошибка загрузки (HTTP %ld)"), (long)status]}];
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (ok) [[NSNotificationCenter defaultCenter] postNotificationName:ILDownloadsChangedNotification object:nil];
                if (completion) completion(ok, outErr);
            });
        }] resume];
    }];
}

- (void)trimAudioCache {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *dir = [self audioCacheDir];
        NSArray *files = [fm contentsOfDirectoryAtPath:dir error:NULL];
        NSMutableArray *entries = [NSMutableArray array];
        unsigned long long total = 0;
        for (NSString *name in files) {
            if (![name.pathExtension isEqualToString:@"m4a"]) continue;
            NSString *path = [dir stringByAppendingPathComponent:name];
            NSDictionary *a = [fm attributesOfItemAtPath:path error:NULL];
            if (!a) continue;
            unsigned long long sz = [a fileSize];
            total += sz;
            [entries addObject:@{@"path": path, @"size": @(sz), @"date": a[NSFileModificationDate] ?: [NSDate distantPast]}];
        }
        if (total <= 300ULL * 1024 * 1024) return;
        [entries sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [a[@"date"] compare:b[@"date"]];
        }];
        for (NSDictionary *e in entries) {
            if (total <= 200ULL * 1024 * 1024) break;
            [fm removeItemAtPath:e[@"path"] error:NULL];
            total -= [e[@"size"] unsignedLongLongValue];
        }
    });
}

#pragma mark - Control

- (void)playTracks:(NSArray<ILTrack *> *)tracks startIndex:(NSInteger)index {
    if (tracks.count == 0) return;
    if (index < 0) index = 0;
    if (index >= (NSInteger)tracks.count) index = (NSInteger)tracks.count - 1;
    _queue = [tracks mutableCopy];
    _index = index;
    _didRetry = NO;
    [self loadCurrentTrackWithResumeTime:0.0 resetRetry:YES];
}

- (void)loadCurrentTrackWithResumeTime:(NSTimeInterval)resumeTime resetRetry:(BOOL)resetRetry {
    ILTrack *track = self.currentTrack;
    if (!track) return;
    if (![_sessionTrackVideoId isEqualToString:track.videoId]) {
        [self scrobbleIfNeeded];
        _sessionTrackVideoId = track.videoId;
        _sessionPlayed = NO;
        _scrobbledCurrent = NO;
        _nowPlayingSent = NO;
        _sessionListened = 0;
    }
    if (resetRetry) _didRetry = NO;
    _loadGeneration++;
    NSInteger gen = _loadGeneration;
    [_downloadTask cancel];
    _downloadTask = nil;
    [self removeItemObserverIfNeeded];
    [_player pause];
    [_player replaceCurrentItemWithPlayerItem:nil];
    _loading = YES;
    _playing = NO;
    _pendingDuration = track.duration;
    _resumeTime = resumeTime;
    self.lastError = nil;
    [self notifyState];
    [self updateNowPlaying];
    [self savePlaybackState];
    ILLog(@"player: load %@ (%@)", track.videoId, track.title);

    NSString *dlPath = [self downloadedAudioPathForVideo:track.videoId];
    NSDictionary *dlAttrs = [[NSFileManager defaultManager] attributesOfItemAtPath:dlPath error:NULL];
    if (dlAttrs && [dlAttrs fileSize] > 100000) {
        ILLog(@"player: using downloaded file for %@ (%llu bytes)", track.videoId, [dlAttrs fileSize]);
        ILFixM4ADuration(dlPath);
        [self writeMetaForTrack:track dir:[self downloadsDir]];
        [self startPlaybackWithLocalPath:dlPath resumeTime:resumeTime];
        return;
    }
    NSString *localPath = [self localAudioPathForVideo:track.videoId];
    NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:localPath error:NULL];
    if (attrs && [attrs fileSize] > 100000) {
        ILLog(@"player: using cached file for %@ (%llu bytes)", track.videoId, [attrs fileSize]);
        ILFixM4ADuration(localPath);
        [self writeMetaForTrack:track dir:[self audioCacheDir]];
        [self startPlaybackWithLocalPath:localPath resumeTime:resumeTime];
        return;
    }
    [[ILInnerTube shared] resolveAudioForVideo:track.videoId completion:^(NSURL *url, NSString *userAgent, NSError *error) {
        if (gen != self->_loadGeneration) return;
        if (!url) {
            self->_loading = NO;
            self->_playing = NO;
            self.lastError = error.localizedDescription ?: ILTR(@"Не удалось открыть поток");
            ILLog(@"player: resolve failed %@: %@", track.videoId, self.lastError);
            [self notifyState];
            [self updateNowPlaying];
            [[NSNotificationCenter defaultCenter] postNotificationName:ILPlayerErrorNotification object:nil userInfo:@{@"message": self.lastError}];
            return;
        }
        [self downloadTrackWithURL:url userAgent:userAgent localPath:localPath videoId:track.videoId resumeTime:resumeTime generation:gen];
    }];
}

- (void)downloadTrackWithURL:(NSURL *)url userAgent:(NSString *)ua localPath:(NSString *)localPath videoId:(NSString *)videoId
                  resumeTime:(NSTimeInterval)resumeTime generation:(NSInteger)gen {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 20;
    [req setValue:(ua ?: @"") forHTTPHeaderField:@"User-Agent"];
    // Range-запрос снимает троттлинг googlevideo (без него скорость ~32 КБ/с)
    [req setValue:@"bytes=0-" forHTTPHeaderField:@"Range"];
    if (!_downloadSession) {
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        cfg.timeoutIntervalForRequest = 20;
        cfg.timeoutIntervalForResource = 120;
        cfg.HTTPShouldSetCookies = NO;
        cfg.HTTPCookieStorage = nil;
        cfg.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
        _downloadSession = [NSURLSession sessionWithConfiguration:cfg];
    }
    NSDate *started = [NSDate date];
    __weak ILPlayer *weak = self;
    ILLog(@"player: GET %@...", [req.URL.absoluteString substringToIndex:MIN((NSUInteger)120, req.URL.absoluteString.length)]);
    _downloadTask = [_downloadSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSInteger status = [resp isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        BOOL ok = (err == nil && data.length > 0 && (status == 200 || status == 206));
        NSTimeInterval took = -[started timeIntervalSinceNow];
        if (err) ILLog(@"player: download error %@ status=%ld err=%@", videoId, (long)status, err.localizedDescription);
        if (!ok) {
            NSString *body = data.length ? [[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(0, MIN(data.length, (NSUInteger)400))] encoding:NSUTF8StringEncoding] : @"";
            NSHTTPURLResponse *hr = [resp isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)resp : nil;
            ILLog(@"player: bad response %@ status=%ld hdrs=%@ body=%@", videoId, (long)status, hr.allHeaderFields, body);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            ILPlayer *s = weak;
            if (!s || gen != s->_loadGeneration) return;
            s->_downloadTask = nil;
            if (!ok) {
                ILLog(@"player: download failed %@ status=%ld err=%@", videoId, (long)status, err.localizedDescription);
                [s handlePlaybackFailure];
                return;
            }
            BOOL written = [data writeToFile:localPath atomically:YES];
            ILLog(@"player: downloaded %@ %lu bytes in %.1fs status=%ld written=%d", videoId, (unsigned long)data.length, took, (long)status, written);
            if (!written) {
                [s handlePlaybackFailure];
                return;
            }
            ILFixM4ADuration(localPath);
            ILTrack *ct = [s currentTrack];
            if (ct && [ct.videoId isEqualToString:videoId]) {
                [s writeMetaForTrack:ct dir:[s audioCacheDir]];
            }
            [[NSNotificationCenter defaultCenter] postNotificationName:ILDownloadsChangedNotification object:nil];
            [s trimAudioCache];
            // _resumeTime мог измениться, пока трек качался (пользователь ткнул в прогресс)
            [s startPlaybackWithLocalPath:localPath resumeTime:s->_resumeTime];
        });
    }];
    [_downloadTask resume];
}

- (void)startPlaybackWithLocalPath:(NSString *)path resumeTime:(NSTimeInterval)resumeTime {
    [self removeItemObserverIfNeeded];
    NSURL *fileURL = [NSURL fileURLWithPath:path];
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:fileURL options:nil];
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    [_player replaceCurrentItemWithPlayerItem:item];
    [self addItemObserver:item];
    [[AVAudioSession sharedInstance] setActive:YES error:NULL];
    if (resumeTime > 0.5) {
        __weak ILPlayer *weak = self;
        [_player seekToTime:CMTimeMakeWithSeconds(resumeTime, 600) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL finished) {
            ILPlayer *s = weak;
            if (s) [s->_player play];
        }];
    } else {
        [_player play];
    }
    [self loadArtworkForTrack:self.currentTrack];
    [self updateNowPlaying];
}

- (void)addItemObserver:(AVPlayerItem *)item {
    [item addObserver:self forKeyPath:@"status" options:NSKeyValueObservingOptionNew context:NULL];
    _observingItem = YES;
}

- (void)removeItemObserverIfNeeded {
    if (!_observingItem) return;
    AVPlayerItem *item = _player.currentItem;
    if (item) {
        @try { [item removeObserver:self forKeyPath:@"status"]; } @catch (__unused NSException *e) {}
    }
    _observingItem = NO;
}

- (void)dealloc {
    [_sleepTimer invalidate];
    [_downloadTask cancel];
    [self removeItemObserverIfNeeded];
    [_player removeTimeObserver:_timeObserver];
    [_player removeObserver:self forKeyPath:@"timeControlStatus"];
}

- (void)togglePlayPause {
    if (!self.currentTrack) return;
    if (_loading) {
        // отменяем загрузку/буферизацию
        _loadGeneration++;
        [_downloadTask cancel];
        _downloadTask = nil;
        [_player pause];
        _loading = NO;
        _playing = NO;
        [self notifyState];
        [self updateNowPlaying];
        return;
    }
    if (_playing) {
        [self pause];
    } else {
        [self resume];
    }
}

- (void)pause {
    [self scrobbleIfNeeded];
    _loadGeneration++;
    [_downloadTask cancel];
    _downloadTask = nil;
    [_player pause];
    _playing = NO;
    _loading = NO;
    [self notifyState];
    [self updateNowPlaying];
    [self savePlaybackState];
}

- (void)resume {
    if (!self.currentTrack) return;
    if (!_player.currentItem) {
        [self loadCurrentTrackWithResumeTime:_resumeTime resetRetry:YES];
        return;
    }
    [[AVAudioSession sharedInstance] setActive:YES error:NULL];
    _playing = YES;
    [_player play];
    [self notifyState];
    [self updateNowPlaying];
}

- (void)next {
    NSInteger n = (NSInteger)_queue.count;
    if (n == 0) return;
    NSInteger nextIndex = -1;
    if (_shuffle && n > 1) {
        do { nextIndex = (NSInteger)arc4random_uniform((uint32_t)n); } while (nextIndex == _index);
    } else if (_index + 1 < n) {
        nextIndex = _index + 1;
    }
    if (nextIndex >= 0) {
        _index = nextIndex;
        _didRetry = NO;
        [self loadCurrentTrackWithResumeTime:0 resetRetry:YES];
    } else {
        [_player seekToTime:kCMTimeZero];
        [self pause];
    }
}

- (void)previous {
    NSInteger n = (NSInteger)_queue.count;
    if (n == 0) return;
    if ([self currentTime] > 3.0) { [self seekTo:0]; return; }
    NSInteger prevIndex = -1;
    if (_shuffle && n > 1) {
        do { prevIndex = (NSInteger)arc4random_uniform((uint32_t)n); } while (prevIndex == _index);
    } else if (_index > 0) {
        prevIndex = _index - 1;
    }
    if (prevIndex >= 0) {
        _index = prevIndex;
        _didRetry = NO;
        [self loadCurrentTrackWithResumeTime:0 resetRetry:YES];
    } else {
        [self seekTo:0];
    }
}

- (void)seekTo:(NSTimeInterval)time {
    ILTrack *track = self.currentTrack;
    if (!track) return;
    if (time < 0) time = 0;
    NSTimeInterval d = [self duration];
    if (d <= 0) d = (NSTimeInterval)track.duration;
    if (d > 0 && time > d) time = d;
    if (!_player.currentItem) {
        // Трек ещё грузится/качается — запоминаем позицию, с неё и начнём воспроизведение
        _resumeTime = time;
        _pendingDuration = track.duration;
        ILLog(@"player: pending seek %@ -> %.1fs (loading)", track.videoId, time);
        [self updateNowPlaying];
        [self savePlaybackState];
        [[NSNotificationCenter defaultCenter] postNotificationName:ILPlayerProgressNotification object:nil];
        return;
    }
    if (d > 0 && time > d - 0.12) time = d - 0.12; // не втыкаемся ровно в конец
    _resumeTime = time;
    __weak ILPlayer *weak = self;
    [_player seekToTime:CMTimeMakeWithSeconds(time, 600) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL finished) {
        ILPlayer *s = weak;
        if (!s) return;
        if (s->_playing && s->_player.rate == 0 && s->_player.currentItem) {
            [s->_player play];
        }
        [s updateNowPlaying];
        [[NSNotificationCenter defaultCenter] postNotificationName:ILPlayerProgressNotification object:nil];
        ILLog(@"player: seeked %@ -> %.1fs finished=%d", s.currentTrack.videoId, time, finished);
    }];
    [self updateNowPlaying];
    [self savePlaybackState];
}

- (void)toggleShuffle {
    _shuffle = !_shuffle;
    [self notifyState];
    [self savePlaybackState];
}

- (void)setShuffleEnabled:(BOOL)on {
    _shuffle = on;
    [self notifyState];
    [self savePlaybackState];
}

- (void)insertPlayNext:(ILTrack *)track {
    if (!track) return;
    if (_queue.count == 0 || !self.currentTrack || !_player.currentItem) { [self playTracks:@[track] startIndex:0]; return; }
    NSInteger idx = _index + 1;
    if (idx > (NSInteger)_queue.count) idx = (NSInteger)_queue.count;
    [_queue insertObject:track atIndex:idx];
    [self notifyState];
}

- (void)addToQueue:(ILTrack *)track {
    if (!track) return;
    if (_queue.count == 0 || !self.currentTrack || !_player.currentItem) { [self playTracks:@[track] startIndex:0]; return; }
    [_queue addObject:track];
    [self notifyState];
}

- (void)removeQueueAtIndex:(NSInteger)idx {
    if (idx < 0 || idx >= (NSInteger)_queue.count) return;
    if (idx == _index) return; // текущий не трогаем
    [_queue removeObjectAtIndex:idx];
    if (idx < _index) _index--;
    [self notifyState];
}

- (void)cycleRepeatMode {
    _repeatMode = (_repeatMode + 1) % 3;
    [self notifyState];
    [self savePlaybackState];
}

- (void)setSleepTimerMinutes:(NSInteger)minutes {
    [_sleepTimer invalidate];
    _sleepTimer = nil;
    _sleepFireDate = nil;
    if (minutes > 0) {
        _sleepFireDate = [NSDate dateWithTimeIntervalSinceNow:minutes * 60.0];
        _sleepTimer = [NSTimer scheduledTimerWithTimeInterval:minutes * 60.0 target:self selector:@selector(onSleepTimerFired:) userInfo:nil repeats:NO];
        ILLog(@"player: sleep timer %ld min", (long)minutes);
    }
    [self notifyState];
}

- (void)onSleepTimerFired:(NSTimer *)timer {
    _sleepTimer = nil;
    _sleepFireDate = nil;
    ILLog(@"player: sleep timer fired, pausing");
    [self pause];
    [self notifyState];
}

- (NSTimeInterval)sleepTimerRemaining {
    return _sleepFireDate ? [_sleepFireDate timeIntervalSinceNow] : 0;
}

- (void)playAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_queue.count) return;
    _index = index;
    _didRetry = NO;
    [self loadCurrentTrackWithResumeTime:0 resetRetry:YES];
}

#pragma mark - Now Playing / Remote

- (MPNowPlayingInfoCenter *)infoCenter { return [MPNowPlayingInfoCenter defaultCenter]; }

- (void)updateNowPlaying {
    ILTrack *t = self.currentTrack;
    if (!t) { [self infoCenter].nowPlayingInfo = nil; return; }
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[MPMediaItemPropertyTitle] = t.title ?: @"";
    info[MPMediaItemPropertyArtist] = t.artist ?: @"";
    info[MPMediaItemPropertyAlbumTitle] = @"iList";
    NSTimeInterval d = [self duration];
    if (d <= 0) d = t.duration;
    if (d > 0) info[MPMediaItemPropertyPlaybackDuration] = @(d);
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @([self currentTime]);
    info[MPNowPlayingInfoPropertyPlaybackRate] = @(_playing ? 1.0 : 0.0);
    if (_artworkImage) {
        UIImage *img = _artworkImage;
        MPMediaItemArtwork *art = [[MPMediaItemArtwork alloc] initWithBoundsSize:CGSizeMake(600, 600) requestHandler:^UIImage * _Nonnull(CGSize size) { return img; }];
        info[MPMediaItemPropertyArtwork] = art;
    }
    [self infoCenter].nowPlayingInfo = info;
}

- (void)loadArtworkForTrack:(ILTrack *)track {
    if (!track) return;
    NSString *vid = track.videoId;
    if ([_artworkVideoId isEqualToString:vid] && _artworkImage) return;
    _artworkVideoId = vid;
    _artworkImage = nil;
    __weak ILPlayer *weak = self;
    [[ILArtwork class] imageForURLString:[ILArtwork largeThumbForVideoId:vid] completion:^(UIImage *image) {
        ILPlayer *s = weak;
        if (s && image && [s->_artworkVideoId isEqualToString:vid]) {
            s->_artworkImage = image;
            [s updateNowPlaying];
            [s notifyState];
        }
    }];
}

- (void)setupRemoteCommands {
    MPRemoteCommandCenter *cc = [MPRemoteCommandCenter sharedCommandCenter];
    __weak ILPlayer *weak = self;
    [cc.playCommand setEnabled:YES];
    [cc.playCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        [weak resume]; return MPRemoteCommandHandlerStatusSuccess;
    }];
    [cc.pauseCommand setEnabled:YES];
    [cc.pauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        [weak pause]; return MPRemoteCommandHandlerStatusSuccess;
    }];
    [cc.togglePlayPauseCommand setEnabled:YES];
    [cc.togglePlayPauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        [weak togglePlayPause]; return MPRemoteCommandHandlerStatusSuccess;
    }];
    [cc.nextTrackCommand setEnabled:YES];
    [cc.nextTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        [weak next]; return MPRemoteCommandHandlerStatusSuccess;
    }];
    [cc.previousTrackCommand setEnabled:YES];
    [cc.previousTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        [weak previous]; return MPRemoteCommandHandlerStatusSuccess;
    }];
    [cc.changePlaybackPositionCommand setEnabled:YES];
    [cc.changePlaybackPositionCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        MPChangePlaybackPositionCommandEvent *e = (MPChangePlaybackPositionCommandEvent *)event;
        [weak seekTo:e.positionTime]; return MPRemoteCommandHandlerStatusSuccess;
    }];
}

@end
