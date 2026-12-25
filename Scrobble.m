#import "Scrobble.h"
#import "Log.h"
#import <CommonCrypto/CommonDigest.h>
#import "Localization.h"

static NSString *const kLastFmKey = @"b78b45822bf96da886e41623cd85a280";
static NSString *const kLastFmSecret = @"2194dc94997f0d60e65266c8fb832095";

static NSString *SEncode(NSString *s) {
    NSMutableCharacterSet *cs = [[NSCharacterSet URLQueryAllowedCharacterSet] mutableCopy];
    [cs removeCharactersInString:@"&+=?#"];
    return [s stringByAddingPercentEncodingWithAllowedCharacters:cs] ?: @"";
}

static NSString *SMD5(NSString *s) {
    NSData *data = [s dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
    CC_MD5(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *hex = [NSMutableString string];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
    return hex;
}

@implementation ILScrobble

+ (NSURLSession *)session {
    static NSURLSession *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        cfg.timeoutIntervalForRequest = 15;
        cfg.HTTPShouldSetCookies = NO;
        cfg.HTTPCookieStorage = nil;
        s = [NSURLSession sessionWithConfiguration:cfg];
    });
    return s;
}

#pragma mark - ListenBrainz

+ (NSString *)listenBrainzToken {
    return [[NSUserDefaults standardUserDefaults] stringForKey:@"il_listenbrainz_token"] ?: @"";
}
+ (void)setListenBrainzToken:(NSString *)token {
    NSString *t = [token stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    [[NSUserDefaults standardUserDefaults] setObject:t forKey:@"il_listenbrainz_token"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

+ (void)listenBrainzSubmit:(NSDictionary *)payload {
    NSString *token = [self listenBrainzToken];
    if (token.length == 0) return;
    NSURL *url = [NSURL URLWithString:@"https://api.listenbrainz.org/1/submit-listens"];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 15;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:[@"Token " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:payload options:0 error:NULL];
    [[[self session] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSInteger status = [resp isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        if (err || status < 200 || status >= 300) ILLog(@"scrobble LB: error status=%ld %@", (long)status, err.localizedDescription ?: @"");
        else ILLog(@"scrobble LB: ok status=%ld", (long)status);
    }] resume];
}

#pragma mark - Last.fm

+ (NSString *)lastFmSessionKey { return [[NSUserDefaults standardUserDefaults] stringForKey:@"il_lastfm_key"] ?: @""; }
+ (NSString *)lastFmUsername { return [[NSUserDefaults standardUserDefaults] stringForKey:@"il_lastfm_user"] ?: @""; }
+ (void)setLastFmSessionKey:(NSString *)key username:(NSString *)name {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:key ?: @"" forKey:@"il_lastfm_key"];
    [d setObject:name ?: @"" forKey:@"il_lastfm_user"];
    [d synchronize];
}

+ (void)lastFmCallMethod:(NSString *)method params:(NSDictionary *)params completion:(void (^)(id json, NSError *error))completion {
    NSMutableDictionary *all = [NSMutableDictionary dictionaryWithDictionary:params ?: @{}];
    all[@"method"] = method;
    all[@"api_key"] = kLastFmKey;
    all[@"format"] = @"json";
    NSArray *keys = [all.allKeys sortedArrayUsingSelector:@selector(compare:)];
    NSMutableString *sigBase = [NSMutableString string];
    for (NSString *k in keys) [sigBase appendFormat:@"%@%@", k, all[k]];
    [sigBase appendString:kLastFmSecret];
    all[@"api_sig"] = SMD5(sigBase);
    NSMutableArray *pairs = [NSMutableArray array];
    for (NSString *k in all) [pairs addObject:[NSString stringWithFormat:@"%@=%@", SEncode(k), SEncode([NSString stringWithFormat:@"%@", all[k]])]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://ws.audioscrobbler.com/2.0/"]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 15;
    [req setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = [[pairs componentsJoinedByString:@"&"] dataUsingEncoding:NSUTF8StringEncoding];
    [[[self session] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        NSError *outErr = err;
        if (!outErr && [json isKindOfClass:[NSDictionary class]] && json[@"error"]) {
            NSString *msg = [NSString stringWithFormat:@"Last.fm: %@", json[@"message"] ?: [NSString stringWithFormat:ILTR(@"ошибка %@"), json[@"error"]]];
            outErr = [NSError errorWithDomain:@"iList" code:[json[@"error"] integerValue] userInfo:@{NSLocalizedDescriptionKey: msg}];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(json, outErr); });
    }] resume];
}

+ (void)lastFmRequestTokenWithCompletion:(void (^)(NSString *token, NSError *error))completion {
    [self lastFmCallMethod:@"auth.getToken" params:@{} completion:^(id json, NSError *error) {
        if (error || ![json isKindOfClass:[NSDictionary class]]) {
            if (completion) completion(nil, error ?: [NSError errorWithDomain:@"iList" code:1 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Не удалось получить токен Last.fm")}]);
            return;
        }
        if (completion) completion(json[@"token"], nil);
    }];
}

+ (NSString *)lastFmAuthURLForToken:(NSString *)token {
    return [NSString stringWithFormat:@"https://www.last.fm/api/auth/?api_key=%@&token=%@", kLastFmKey, SEncode(token ?: @"")];
}

+ (void)lastFmFetchSessionForToken:(NSString *)token completion:(void (^)(NSString *username, NSError *error))completion {
    [self lastFmCallMethod:@"auth.getSession" params:@{@"token": token ?: @""} completion:^(id json, NSError *error) {
        NSDictionary *sess = [json isKindOfClass:[NSDictionary class]] ? json[@"session"] : nil;
        if (error || ![sess isKindOfClass:[NSDictionary class]] || ![sess[@"key"] isKindOfClass:[NSString class]]) {
            if (completion) completion(nil, error ?: [NSError errorWithDomain:@"iList" code:401 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Вход в Last.fm не подтверждён")}]);
            return;
        }
        NSString *name = sess[@"name"] ?: @"";
        [self setLastFmSessionKey:sess[@"key"] username:name];
        if (completion) completion(name, nil);
    }];
}

#pragma mark - Public

+ (void)nowPlayingTrack:(ILTrack *)track {
    if (!track || track.title.length == 0 || track.firstArtist.length == 0) return;
    NSString *lb = [self listenBrainzToken];
    if (lb.length) {
        NSDictionary *meta = @{@"artist_name": track.firstArtist, @"track_name": track.title,
                               @"release_name": track.album.length ? track.album : @"iList",
                               @"additional_info": @{@"media_player": @"iList"}};
        [self listenBrainzSubmit:@{@"listen_type": @"playing_now", @"payload": @[@{@"track_metadata": meta}]}];
    }
    NSString *sk = [self lastFmSessionKey];
    if (sk.length) {
        [self lastFmCallMethod:@"track.updateNowPlaying" params:@{@"artist": track.firstArtist, @"track": track.title, @"sk": sk} completion:^(id json, NSError *error) {
            if (error) ILLog(@"scrobble LastFM np: %@", error.localizedDescription);
        }];
    }
}

+ (void)scrobbleTrack:(ILTrack *)track {
    if (!track || track.title.length == 0 || track.firstArtist.length == 0) return;
    long long ts = (long long)[[NSDate date] timeIntervalSince1970];
    NSString *lb = [self listenBrainzToken];
    if (lb.length) {
        NSDictionary *meta = @{@"artist_name": track.firstArtist, @"track_name": track.title,
                               @"release_name": track.album.length ? track.album : @"iList",
                               @"additional_info": @{@"media_player": @"iList"}};
        [self listenBrainzSubmit:@{@"listen_type": @"single", @"payload": @[@{@"listened_at": @(ts), @"track_metadata": meta}]}];
    }
    NSString *sk = [self lastFmSessionKey];
    if (sk.length) {
        [self lastFmCallMethod:@"track.scrobble" params:@{@"artist": track.firstArtist, @"track": track.title, @"timestamp": @(ts), @"sk": sk} completion:^(id json, NSError *error) {
            if (error) ILLog(@"scrobble LastFM: %@", error.localizedDescription);
            else ILLog(@"scrobble LastFM: ok");
        }];
    }
}

@end
