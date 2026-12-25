#import "Models.h"

@implementation ILTrack
+ (instancetype)trackWithVideoId:(NSString *)videoId title:(NSString *)title artist:(NSString *)artist duration:(NSInteger)duration {
    ILTrack *t = [ILTrack new];
    t.videoId = videoId ?: @"";
    t.title = title ?: @"";
    t.artist = artist ?: @"";
    t.duration = duration;
    return t;
}
- (NSString *)firstArtist {
    if (self.artist.length == 0) return @"";
    return [[self.artist componentsSeparatedByString:@" · "] firstObject] ?: self.artist;
}
- (NSDictionary *)toDict {
    return @{@"videoId": self.videoId ?: @"", @"title": self.title ?: @"", @"artist": self.artist ?: @"",
             @"album": self.album ?: @"", @"year": @(self.year), @"duration": @(self.duration)};
}
+ (instancetype)fromDict:(NSDictionary *)d {
    ILTrack *t = [self trackWithVideoId:d[@"videoId"] title:d[@"title"] artist:d[@"artist"] duration:[d[@"duration"] integerValue]];
    t.album = d[@"album"] ?: @"";
    t.year = [d[@"year"] integerValue];
    return t;
}
@end

@implementation ILPlaylist
- (NSDictionary *)toDict {
    return @{@"browseId": self.browseId ?: @"", @"playlistId": self.playlistId ?: @"", @"title": self.title ?: @"",
             @"author": self.author ?: @"", @"cover": self.coverURLString ?: @"", @"count": @(self.trackCount), @"liked": @(self.isLiked)};
}
+ (instancetype)fromDict:(NSDictionary *)d {
    ILPlaylist *p = [ILPlaylist new];
    p.browseId = d[@"browseId"] ?: @"";
    p.playlistId = d[@"playlistId"] ?: @"";
    p.title = d[@"title"] ?: @"";
    p.author = d[@"author"] ?: @"";
    p.coverURLString = d[@"cover"] ?: @"";
    p.trackCount = [d[@"count"] integerValue];
    p.isLiked = [d[@"liked"] boolValue];
    return p;
}
@end

@implementation ILAccountInfo
@end

@implementation ILHomeItem
@end

@implementation ILArtistPage
@end

@implementation ILHomeShelf
@end

@implementation ILHomeChip
@end

@implementation ILHomeData
@end
