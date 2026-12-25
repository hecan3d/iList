#import <Foundation/Foundation.h>
#import "Models.h"

extern NSString *const ILAuthChangedNotification;
extern NSString *const ILLikesChangedNotification;
extern NSString *const ILPlaylistsChangedNotification;

@interface ILInnerTube : NSObject
+ (instancetype)shared;

@property (nonatomic, readonly, getter=isLoggedIn) BOOL loggedIn;
@property (nonatomic, copy) NSString *accountName;
@property (nonatomic, copy) NSString *accountEmail;
@property (nonatomic, copy) NSString *accountThumb;

@property (nonatomic, copy, readonly) NSString *cookie;
@property (nonatomic, copy, readonly) NSString *visitorData;
@property (nonatomic, copy, readonly) NSString *authUser;
@property (nonatomic, copy, readonly) NSString *dataSyncId;

// Auth
- (void)loginWithCookie:(NSString *)cookie visitorData:(NSString *)visitorData dataSyncId:(NSString *)dataSyncId authUser:(NSString *)authUser
             completion:(void (^)(ILAccountInfo *info, NSError *error))completion;
- (void)fetchAccountInfoWithCompletion:(void (^)(ILAccountInfo *info, NSError *error))completion;
- (void)logout;

// API
- (void)fetchHomeWithParams:(NSString *)params completion:(void (^)(ILHomeData *data, NSError *error))completion;
- (void)search:(NSString *)query completion:(void (^)(NSArray<ILTrack *> *tracks, NSError *error))completion;
- (void)searchAll:(NSString *)query completion:(void (^)(NSArray<ILTrack *> *tracks, NSArray<ILHomeItem *> *cards, NSError *error))completion;
- (void)suggestionsForQuery:(NSString *)query completion:(void (^)(NSArray<NSString *> *items))completion;
- (void)fetchUserPlaylistsWithCompletion:(void (^)(NSArray<ILPlaylist *> *playlists, NSError *error))completion;
- (void)browsePlaylist:(ILPlaylist *)playlist completion:(void (^)(ILPlaylist *full, NSArray<ILTrack *> *tracks, NSError *error))completion;
- (void)resolveAudioForVideo:(NSString *)videoId completion:(void (^)(NSURL *url, NSString *userAgent, NSError *error))completion;
- (void)fetchArtist:(NSString *)browseId completion:(void (^)(ILArtistPage *page, NSError *error))completion;
- (void)fetchRadioForVideo:(NSString *)videoId completion:(void (^)(NSArray<ILTrack *> *tracks, NSError *error))completion;
- (void)fetchLyricsForTitle:(NSString *)title artist:(NSString *)artist duration:(NSInteger)duration
                 completion:(void (^)(NSDictionary *result, NSError *error))completion;

// Likes
- (BOOL)isVideoLiked:(NSString *)videoId;
- (void)refreshLikedWithCompletion:(void (^)(NSError *error))completion;
- (void)setLiked:(BOOL)liked forVideo:(NSString *)videoId completion:(void (^)(NSError *error))completion;

// Playlist mutations
- (void)createPlaylistWithTitle:(NSString *)title videoIds:(NSArray<NSString *> *)videoIds
                     completion:(void (^)(ILPlaylist *playlist, NSError *error))completion;
- (void)addVideo:(NSString *)videoId toPlaylist:(ILPlaylist *)playlist completion:(void (^)(NSError *error))completion;
- (void)removeTrack:(ILTrack *)track fromPlaylist:(ILPlaylist *)playlist completion:(void (^)(NSError *error))completion;
- (void)renamePlaylist:(ILPlaylist *)playlist title:(NSString *)title completion:(void (^)(NSError *error))completion;
- (void)deletePlaylist:(ILPlaylist *)playlist completion:(void (^)(NSError *error))completion;

// stream URL cache (memory, with expiry)
- (BOOL)cachedStreamURL:(NSURL **)outURL userAgent:(NSString **)outUA forVideo:(NSString *)videoId;
- (void)invalidateCachedStreamForVideo:(NSString *)videoId;

+ (NSArray<ILPlaylist *> *)cachedPlaylists;
+ (void)saveCachedPlaylists:(NSArray<ILPlaylist *> *)playlists;
@end
