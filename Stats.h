#import <Foundation/Foundation.h>
#import "Models.h"

@interface ILStats : NSObject
+ (instancetype)shared;

- (void)recordPlayStartForTrack:(ILTrack *)track;
- (void)addListeningTime:(NSTimeInterval)seconds forTrack:(ILTrack *)track;
- (void)flush;
- (NSInteger)playCountForVideo:(NSString *)vid;
- (NSTimeInterval)lastPlayedForVideo:(NSString *)vid;
- (NSTimeInterval)listeningTimeForVideo:(NSString *)vid;

- (ILTrack *)trackMetaForVideo:(NSString *)vid;
- (NSArray<ILTrack *> *)historyTracks;
- (void)clearHistory;

- (NSInteger)totalPlays;
- (NSInteger)uniqueTracksCount;
- (NSTimeInterval)totalListeningTime;
- (NSArray<NSDictionary *> *)topTracksByTime:(NSInteger)limit;
- (NSArray<NSDictionary *> *)topArtistsByTime:(NSInteger)limit;
- (NSArray<NSNumber *> *)playsByDayForLastDays:(NSInteger)days;
- (NSArray<NSNumber *> *)playsByHour;

- (NSArray<NSString *> *)searchHistory;
- (void)addSearchQuery:(NSString *)q;
- (void)clearSearchHistory;
@end
