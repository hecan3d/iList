#import "TrackMenu.h"
#import "Theme.h"
#import "InnerTube.h"
#import "Player.h"
#import "Localization.h"

static void ILMenuAlert(UIViewController *vc, NSString *title, NSString *message) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Ок") style:UIAlertActionStyleDefault handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}

void ILShowToast(UIView *view, NSString *text) {
    if (!view || text.length == 0) return;
    UIView *old = [view viewWithTag:0x70A57];
    if (old) [old removeFromSuperview];
    UILabel *l = [[UILabel alloc] init];
    l.tag = 0x70A57;
    l.text = text;
    l.font = [ILTheme semiboldFont:14];
    l.textColor = [UIColor whiteColor];
    l.textAlignment = NSTextAlignmentCenter;
    l.numberOfLines = 2;
    CGSize maxSize = CGSizeMake(view.bounds.size.width - 80, 60);
    CGSize sz = [text boundingRectWithSize:maxSize options:NSStringDrawingUsesLineFragmentOrigin
                                attributes:@{NSFontAttributeName: l.font} context:nil].size;
    CGFloat w = MIN(maxSize.width, ceil(sz.width) + 32);
    CGFloat h = ceil(sz.height) + 18;
    l.frame = CGRectMake((view.bounds.size.width - w) / 2.0, view.bounds.size.height - 170, w, h);
    l.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin;
    l.backgroundColor = [UIColor colorWithWhite:0 alpha:0.82];
    l.layer.cornerRadius = h / 2.0;
    l.clipsToBounds = YES;
    l.alpha = 0;
    [view addSubview:l];
    [UIView animateWithDuration:0.18 animations:^{ l.alpha = 1; } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.3 delay:1.3 options:0 animations:^{ l.alpha = 0; } completion:^(BOOL finished2) {
            [l removeFromSuperview];
        }];
    }];
}

void ILPromptCreatePlaylist(UIViewController *vc, ILTrack *track, void (^onCreated)(ILPlaylist *playlist)) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:ILTR(@"Новый плейлист") message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = ILTR(@"Название");
        tf.autocapitalizationType = UITextAutocapitalizationTypeSentences;
    }];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Создать") style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
        NSString *name = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (name.length == 0) name = ILTR(@"Новый плейлист");
        ILShowToast(vc.view, ILTR(@"Создаём плейлист…"));
        [[ILInnerTube shared] createPlaylistWithTitle:name videoIds:(track ? @[track.videoId] : @[]) completion:^(ILPlaylist *playlist, NSError *error) {
            if (error) { ILMenuAlert(vc, ILTR(@"Не удалось создать плейлист"), error.localizedDescription); return; }
            ILShowToast(vc.view, [NSString stringWithFormat:ILTR(@"Создан плейлист «%@»"), name]);
            if (onCreated) onCreated(playlist);
        }];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}

static void ILShowPlaylistPicker(UIViewController *vc, ILTrack *track) {
    ILShowToast(vc.view, ILTR(@"Загружаем плейлисты…"));
    [[ILInnerTube shared] fetchUserPlaylistsWithCompletion:^(NSArray<ILPlaylist *> *playlists, NSError *error) {
        if (error) { ILMenuAlert(vc, ILTR(@"Не удалось получить плейлисты"), error.localizedDescription); return; }
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:ILTR(@"Добавить в плейлист") message:track.title preferredStyle:UIAlertControllerStyleActionSheet];
        NSInteger added = 0;
        for (ILPlaylist *p in playlists) {
            if (p.isLiked) continue;
            [sheet addAction:[UIAlertAction actionWithTitle:p.title style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
                ILShowToast(vc.view, ILTR(@"Добавляем…"));
                [[ILInnerTube shared] addVideo:track.videoId toPlaylist:p completion:^(NSError *e) {
                    if (e) ILMenuAlert(vc, ILTR(@"Не удалось добавить"), e.localizedDescription);
                    else ILShowToast(vc.view, [NSString stringWithFormat:ILTR(@"Добавлено в «%@»"), p.title]);
                }];
            }]];
            if (++added >= 60) break;
        }
        [sheet addAction:[UIAlertAction actionWithTitle:ILTR(@"Создать новый плейлист…") style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                ILPromptCreatePlaylist(vc, track, nil);
            });
        }]];
        [sheet addAction:[UIAlertAction actionWithTitle:ILTR(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
        [vc presentViewController:sheet animated:YES completion:nil];
    }];
}

void ILShowTrackMenu(UIViewController *vc, ILTrack *track, ILPlaylist *playlist, void (^onChanged)(void)) {
    if (!vc || !track) return;
    ILInnerTube *tube = [ILInnerTube shared];
    ILPlayer *player = [ILPlayer shared];
    BOOL logged = tube.isLoggedIn;
    BOOL liked = [tube isVideoLiked:track.videoId];
    BOOL canRemove = (playlist != nil && track.setVideoId.length > 0 && logged &&
                      (playlist.isLiked || [playlist.author isEqualToString:(tube.accountName ?: @"")] || [playlist.browseId isEqualToString:@"VLLM"] || [playlist.browseId hasPrefix:@"VLPL"]));

    UIAlertController *a = [UIAlertController alertControllerWithTitle:track.title message:track.artist preferredStyle:UIAlertControllerStyleActionSheet];

    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Радио по треку") style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
        ILShowToast(vc.view, ILTR(@"Запускаем радио…"));
        [tube fetchRadioForVideo:track.videoId completion:^(NSArray<ILTrack *> *tracks, NSError *error) {
            if (error || tracks.count == 0) {
                ILMenuAlert(vc, ILTR(@"Радио недоступно"), error.localizedDescription ?: ILTR(@"Не удалось получить список треков"));
                return;
            }
            [player playTracks:tracks startIndex:0];
        }];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Играть следующим") style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
        [player insertPlayNext:track];
        ILShowToast(vc.view, ILTR(@"Играет следующим"));
    }]];
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"В очередь") style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
        [player addToQueue:track];
        ILShowToast(vc.view, ILTR(@"Добавлено в очередь"));
    }]];
    [a addAction:[UIAlertAction actionWithTitle:(liked ? ILTR(@"Убрать из «Мне нравится»") : ILTR(@"Мне нравится")) style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
        if (!logged) { ILMenuAlert(vc, ILTR(@"Войдите в аккаунт"), ILTR(@"Лайки сохраняются в «Мне нравится» YouTube Music — войдите во вкладке «Аккаунт».")); return; }
        [tube setLiked:!liked forVideo:track.videoId completion:^(NSError *error) {
            if (error) { ILMenuAlert(vc, ILTR(@"Не удалось"), error.localizedDescription); return; }
            ILShowToast(vc.view, liked ? ILTR(@"Убрано из «Мне нравится»") : ILTR(@"Добавлено в «Мне нравится»"));
        }];
    }]];
    if ([player isTrackCached:track.videoId]) {
        [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Удалить из кэша") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
            [player deleteCachedVideo:track.videoId];
            ILShowToast(vc.view, ILTR(@"Удалено из кэша"));
            if (onChanged) onChanged();
        }]];
    }
    if (logged) {
        [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Добавить в плейлист…") style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                ILShowPlaylistPicker(vc, track);
            });
        }]];
    }
    if (canRemove) {
        [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Убрать из плейлиста") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
            [tube removeTrack:track fromPlaylist:playlist completion:^(NSError *error) {
                if (error) { ILMenuAlert(vc, ILTR(@"Не удалось убрать трек"), error.localizedDescription); return; }
                ILShowToast(vc.view, ILTR(@"Убрано из плейлиста"));
                if (onChanged) onChanged();
            }];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:ILTR(@"Отмена") style:UIAlertActionStyleCancel handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}
