#import <Foundation/Foundation.h>
#import "Models.h"

extern NSString *const ILPlayerStateChangedNotification;
extern NSString *const ILPlayerProgressNotification;
extern NSString *const ILPlayerErrorNotification;
extern NSString *const ILDownloadsChangedNotification;

@interface ILPlayer : NSObject
+ (instancetype)shared;

@property (nonatomic, readonly) NSArray<ILTrack *> *queue;
@property (nonatomic, readonly) NSInteger currentIndex;
@property (nonatomic, readonly) ILTrack *currentTrack;
@property (nonatomic, readonly, getter=isPlaying) BOOL playing;
@property (nonatomic, readonly, getter=isLoading) BOOL loading;
@property (nonatomic, readonly) NSTimeInterval currentTime;
@property (nonatomic, readonly) NSTimeInterval duration;
@property (nonatomic, copy) NSString *lastError;
@property (nonatomic, readonly) BOOL shuffleEnabled;
@property (nonatomic, readonly) NSInteger repeatMode; // 0 = off, 1 = all, 2 = one
@property (nonatomic, readonly) NSTimeInterval sleepTimerRemaining; // 0 = off

- (void)setupAudioSession;
- (void)setupRemoteCommands;
- (void)restorePlaybackState;
- (void)savePlaybackState;
- (void)playTracks:(NSArray<ILTrack *> *)tracks startIndex:(NSInteger)index;
- (void)togglePlayPause;
- (void)pause;
- (void)resume;
- (void)next;
- (void)previous;
- (void)seekTo:(NSTimeInterval)time;
- (void)toggleShuffle;
- (void)setShuffleEnabled:(BOOL)on;
- (void)cycleRepeatMode;
- (void)setSleepTimerMinutes:(NSInteger)minutes;
- (void)playAtIndex:(NSInteger)index;
- (void)insertPlayNext:(ILTrack *)track;
- (void)addToQueue:(ILTrack *)track;
- (void)removeQueueAtIndex:(NSInteger)index;

// Кэш / офлайн
- (BOOL)isTrackCached:(NSString *)videoId;
- (NSArray<ILTrack *> *)cachedTracks;
- (unsigned long long)cacheSize;
- (void)deleteCachedVideo:(NSString *)videoId;
- (void)clearAllCache;
@end
