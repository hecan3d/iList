#import <UIKit/UIKit.h>
#import "Models.h"

@interface ILTrackCell : UITableViewCell
- (void)configureWithTrack:(ILTrack *)track;
- (void)configureWithTrack:(ILTrack *)track showMore:(BOOL)showMore onMore:(void (^)(void))onMore;
- (void)setCurrentTrack:(BOOL)current;
@end

@interface ILPlaylistCell : UITableViewCell
- (void)configureWithPlaylist:(ILPlaylist *)playlist;
@end
