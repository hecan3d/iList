#import <Foundation/Foundation.h>
#import "Models.h"

@interface ILScrobble : NSObject
+ (void)nowPlayingTrack:(ILTrack *)track;
+ (void)scrobbleTrack:(ILTrack *)track;

+ (NSString *)listenBrainzToken;
+ (void)setListenBrainzToken:(NSString *)token;

+ (NSString *)lastFmSessionKey;
+ (NSString *)lastFmUsername;
+ (void)setLastFmSessionKey:(NSString *)key username:(NSString *)name;
+ (void)lastFmRequestTokenWithCompletion:(void (^)(NSString *token, NSError *error))completion;
+ (NSString *)lastFmAuthURLForToken:(NSString *)token;
+ (void)lastFmFetchSessionForToken:(NSString *)token completion:(void (^)(NSString *username, NSError *error))completion;
@end
