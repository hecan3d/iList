#import <Foundation/Foundation.h>

@interface ILTrack : NSObject
@property (nonatomic, copy) NSString *videoId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
@property (nonatomic, assign) NSInteger year;
@property (nonatomic, copy) NSString *setVideoId;
@property (nonatomic, assign) NSInteger duration; // seconds
+ (instancetype)trackWithVideoId:(NSString *)videoId title:(NSString *)title artist:(NSString *)artist duration:(NSInteger)duration;
- (NSString *)firstArtist;
- (NSDictionary *)toDict;
+ (instancetype)fromDict:(NSDictionary *)d;
@end

@interface ILPlaylist : NSObject
@property (nonatomic, copy) NSString *browseId;   // e.g. VLPL... or VLLM
@property (nonatomic, copy) NSString *playlistId; // without VL
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *author;
@property (nonatomic, copy) NSString *coverURLString;
@property (nonatomic, assign) NSInteger trackCount;
@property (nonatomic, assign) BOOL isLiked;
- (NSDictionary *)toDict;
+ (instancetype)fromDict:(NSDictionary *)d;
@end

@interface ILAccountInfo : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *email;
@property (nonatomic, copy) NSString *thumbnailURLString;
@end

@interface ILHomeItem : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *coverURLString;
@property (nonatomic, copy) NSString *browseId;
@property (nonatomic, copy) NSString *videoId;
@property (nonatomic, copy) NSString *kind; // playlist / album / artist / track
@end

@class ILHomeShelf;
@interface ILArtistPage : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *desc;
@property (nonatomic, copy) NSString *thumbURL;
@property (nonatomic, strong) NSArray<ILTrack *> *topTracks;
@property (nonatomic, strong) NSArray<ILHomeShelf *> *shelves;
@end

@interface ILHomeShelf : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *strapline;
@property (nonatomic, strong) NSArray<ILHomeItem *> *items;
@end

@interface ILHomeChip : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *params;
@end

@interface ILHomeData : NSObject
@property (nonatomic, strong) NSArray<ILHomeChip *> *chips;
@property (nonatomic, strong) NSArray<ILHomeShelf *> *shelves;
@end
