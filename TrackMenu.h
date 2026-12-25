#import <UIKit/UIKit.h>
#import "Models.h"

void ILShowToast(UIView *view, NSString *text);
void ILShowTrackMenu(UIViewController *vc, ILTrack *track, ILPlaylist *playlist, void (^onChanged)(void));
void ILPromptCreatePlaylist(UIViewController *vc, ILTrack *track, void (^onCreated)(ILPlaylist *playlist));
