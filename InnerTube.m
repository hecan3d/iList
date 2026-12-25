#import "InnerTube.h"
#import "Log.h"
#import <CommonCrypto/CommonDigest.h>
#import "Localization.h"

NSString *const ILAuthChangedNotification = @"ILAuthChangedNotification";
NSString *const ILLikesChangedNotification = @"ILLikesChangedNotification";
NSString *const ILPlaylistsChangedNotification = @"ILPlaylistsChangedNotification";

static NSString *ILURLEncode(NSString *s) {
    NSMutableCharacterSet *cs = [[NSCharacterSet URLQueryAllowedCharacterSet] mutableCopy];
    [cs removeCharactersInString:@"&+=?#"];
    return [s stringByAddingPercentEncodingWithAllowedCharacters:cs] ?: @"";
}

static NSString *ILString(id v);
static NSString *ILPickThumbURL(id thumbnails) {
    if (![thumbnails isKindOfClass:[NSArray class]] || [thumbnails count] == 0) return @"";
    NSDictionary *best = nil;
    for (NSDictionary *t in thumbnails) {
        if (![t isKindOfClass:[NSDictionary class]]) continue;
        NSInteger w = [t[@"width"] integerValue];
        if (w >= 200 && w <= 800) { best = t; break; }
        if (!best) best = t;
    }
    return ILString(best[@"url"]) ?: @"";
}

static NSString *const kWebUA = @"Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0";
static NSString *const kWebRemixVersion = @"1.20260707.12.00";
static NSString *const kVisionUA = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";
static NSString *const kVisionOldUA = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15";

#pragma mark - JSON helpers

static void ILCollectKey(id node, NSString *key, NSMutableArray *out) {
    if ([node isKindOfClass:[NSDictionary class]]) {
        id v = node[key];
        if (v) [out addObject:v];
        for (id k in node) ILCollectKey(node[k], key, out);
    } else if ([node isKindOfClass:[NSArray class]]) {
        for (id v in node) ILCollectKey(v, key, out);
    }
}

static NSArray *ILFindAll(id root, NSString *key) {
    NSMutableArray *out = [NSMutableArray array];
    ILCollectKey(root, key, out);
    return out;
}

static id ILFindFirst(id node, NSString *key) {
    if ([node isKindOfClass:[NSDictionary class]]) {
        id v = node[key];
        if (v) return v;
        for (id k in node) {
            id r = ILFindFirst(node[k], key);
            if (r) return r;
        }
    } else if ([node isKindOfClass:[NSArray class]]) {
        for (id v in node) {
            id r = ILFindFirst(v, key);
            if (r) return r;
        }
    }
    return nil;
}

static NSString *ILString(id v) {
    if ([v isKindOfClass:[NSString class]]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
    return nil;
}

static NSString *ILRunsText(id obj) {
    if (![obj isKindOfClass:[NSDictionary class]]) return nil;
    id runs = obj[@"runs"];
    if ([runs isKindOfClass:[NSArray class]]) {
        NSMutableString *s = [NSMutableString string];
        for (id r in runs) {
            if ([r isKindOfClass:[NSDictionary class]]) {
                NSString *t = ILString(r[@"text"]);
                if (t) [s appendString:t];
            }
        }
        return s.length ? s : nil;
    }
    NSString *simple = ILString(obj[@"simpleText"]);
    if (simple.length) return simple;
    return ILString(obj[@"text"]);
}

static NSArray<NSString *> *ILRunTexts(id textObj) {
    NSMutableArray *out = [NSMutableArray array];
    if (![textObj isKindOfClass:[NSDictionary class]]) return out;
    id runs = textObj[@"runs"];
    if ([runs isKindOfClass:[NSArray class]]) {
        for (id r in runs) {
            if ([r isKindOfClass:[NSDictionary class]]) {
                NSString *t = ILString(r[@"text"]);
                if (t.length) [out addObject:t];
            }
        }
    } else {
        NSString *s = ILString(textObj[@"simpleText"]) ?: ILString(textObj[@"text"]);
        if (s.length) [out addObject:s];
    }
    return out;
}

// "3:58" / "1:02:03" -> seconds, or -1 if not a time token
static NSInteger ILParseTimeToken(NSString *t) {
    if (t.length == 0 || t.length > 9) return -1;
    NSArray *parts = [t componentsSeparatedByString:@":"];
    if (parts.count < 2 || parts.count > 3) return -1;
    NSInteger total = 0;
    for (NSString *p in parts) {
        if (p.length == 0 || p.length > 4) return -1;
        for (NSUInteger i = 0; i < p.length; i++) {
            unichar c = [p characterAtIndex:i];
            if (c < '0' || c > '9') return -1;
        }
        total = total * 60 + [p integerValue];
    }
    return total;
}

static BOOL ILIsTypeToken(NSString *t) {
    static NSSet *types;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        types = [NSSet setWithArray:@[@"song", @"video", @"episode", @"single", @"album", @"podcast", @"upload",
                                      @"песня", @"видео", @"альбом", @"сингл", @"подкаст", @"мини-альбом",
                                      @"music video", @"live", @"audio", @"аудио", @"playlist", @"плейлист"]];
    });
    return [types containsObject:t.lowercaseString];
}

static NSString *ILSanitizeDataSyncId(NSString *value) {
    NSString *t = [(value ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSRange r = [t rangeOfString:@"||"];
    NSString *a = (r.location != NSNotFound) ? [t substringToIndex:r.location] : t;
    a = [a stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (a.length == 0 && r.location != NSNotFound) {
        a = [[t substringFromIndex:r.location + 2] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    return a ?: @"";
}

static BOOL ILIsNoiseToken(NSString *t) {
    NSString *l = t.lowercaseString;
    if ([l containsString:@"view"]) return YES;
    if ([l containsString:@"просмотр"]) return YES;
    if ([l containsString:@"прослуш"]) return YES;
    if ([l containsString:@" plays"]) return YES;
    if ([l containsString:@" слушат"]) return YES;
    return NO;
}

#pragma mark - InnerTube private declarations

@interface ILInnerTube (Private)
@property (nonatomic, copy) NSString *playerVisitor;
- (NSDictionary *)webContextAuth:(BOOL)auth;
- (NSURLSessionDataTask *)postMusicEndpoint:(NSString *)endpoint body:(NSDictionary *)body auth:(BOOL)auth
                                 completion:(void (^)(id json, NSError *error))completion;
- (NSArray<ILTrack *> *)tracksFromPlaylistPage:(NSDictionary *)json nextToken:(NSString **)outToken;
- (NSArray<NSDictionary *> *)playerClients;
- (NSURLSessionDataTask *)playerRequestFor:(NSString *)videoId client:(NSDictionary *)c visitor:(NSString *)visitor
                                completion:(void (^)(NSDictionary *result, NSError *error))completion;
- (void)fetchAnonymousVisitorWithCompletion:(void (^)(NSString *visitor))completion;
- (void)storeStreamURL:(NSString *)url userAgent:(NSString *)ua expiresIn:(double)expires forVideo:(NSString *)videoId;
@end

// Постраничная догрузка плейлиста: отдельный объект держит цепочку запросов, без самозахвата блоков
@interface ILPlaylistLoadTask : NSObject
@property (nonatomic, weak) ILInnerTube *tube;
@property (nonatomic, strong) ILPlaylist *full;
@property (nonatomic, assign) BOOL auth;
@property (nonatomic, strong) NSMutableArray<ILTrack *> *all;
@property (nonatomic, assign) NSInteger pages;
@property (nonatomic, copy) void (^completion)(ILPlaylist *, NSArray<ILTrack *> *, NSError *);
- (void)loadToken:(NSString *)tok;
@end

@implementation ILPlaylistLoadTask
- (void)finish {
    self.full.trackCount = (NSInteger)self.all.count;
    void (^c)(ILPlaylist *, NSArray<ILTrack *> *, NSError *) = self.completion;
    self.completion = nil;
    ILLog(@"playlist: done title=%@ tracks=%lu pages=%ld", self.full.title, (unsigned long)self.all.count, (long)self.pages);
    if (c) c(self.full, [self.all copy], nil);
}
- (void)loadToken:(NSString *)tok {
    ILInnerTube *tube = self.tube;
    if (!tube) return;
    if (tok.length == 0 || self.pages >= 25) { [self finish]; return; }
    self.pages++;
    NSDictionary *b = @{@"context": [tube webContextAuth:self.auth], @"continuation": tok};
    [tube postMusicEndpoint:@"browse" body:b auth:self.auth completion:^(id j2, NSError *e2) {
        if (e2) {
            ILLog(@"playlist: continuation error page=%ld %@", (long)self.pages, e2.localizedDescription);
            [self finish];
            return;
        }
        NSString *next = nil;
        NSArray *more = [tube tracksFromPlaylistPage:j2 nextToken:&next];
        ILLog(@"playlist: page=%ld got=%lu next=%d", (long)self.pages, (unsigned long)more.count, next.length > 0);
        if (more.count) [self.all addObjectsFromArray:more];
        if (next.length && more.count) [self loadToken:next];
        else [self finish];
    }];
}
@end

// Разрешение аудиопотока (VISIONOS / VISIONOS_0_1) с обновлением visitor при неудаче
@interface ILResolveTask : NSObject
@property (nonatomic, weak) ILInnerTube *tube;
@property (nonatomic, copy) NSString *videoId;
@property (nonatomic, copy) void (^completion)(NSURL *, NSString *, NSError *);
@property (nonatomic, assign) NSInteger visitorRefreshes;
@property (nonatomic, copy) NSString *lastReason;
- (void)runWithVisitor:(NSString *)visitor index:(NSInteger)idx;
@end

@implementation ILResolveTask
- (void)finishURL:(NSURL *)url userAgent:(NSString *)ua error:(NSError *)error {
    void (^c)(NSURL *, NSString *, NSError *) = self.completion;
    self.completion = nil;
    if (c) c(url, ua, error);
}
- (void)runWithVisitor:(NSString *)visitor index:(NSInteger)idx {
    ILInnerTube *tube = self.tube;
    if (!tube) return;
    NSArray<NSDictionary *> *clients = [tube playerClients];
    if (idx >= (NSInteger)clients.count) {
        if (self.visitorRefreshes < 3) {
            self.visitorRefreshes++;
            ILLog(@"resolve: %@ all clients failed (%@), refresh visitor #%ld", self.videoId, self.lastReason, (long)self.visitorRefreshes);
            [tube fetchAnonymousVisitorWithCompletion:^(NSString *v) {
                ILResolveTask *s = self; // strong: держит цепочку запросов живой
                if (v.length > 20) { s.tube.playerVisitor = v; } else { s.tube.playerVisitor = @""; }
                [s runWithVisitor:(v.length > 20 ? v : visitor) index:0];
            }];
        } else {
            NSString *msg = self.lastReason.length ? self.lastReason : ILTR(@"Не удалось получить поток");
            [self finishURL:nil userAgent:nil error:[NSError errorWithDomain:@"iList" code:31 userInfo:@{NSLocalizedDescriptionKey: msg}]];
        }
        return;
    }
    NSDictionary *c = clients[idx];
    ILLog(@"resolve: %@ client=%@/%@ visitor=%lu:%@", self.videoId, c[@"name"], c[@"version"], (unsigned long)visitor.length, [visitor substringToIndex:MIN((NSUInteger)16, visitor.length)]);
    [tube playerRequestFor:self.videoId client:c visitor:visitor completion:^(NSDictionary *result, NSError *error) {
        ILResolveTask *s = self; // strong: держит цепочку запросов живой
        if (error) { [s finishURL:nil userAgent:nil error:error]; return; }
        NSString *st = result[@"status"];
        id json = result[@"json"];
        if ([st isEqualToString:@"OK"]) {
            NSArray *formats = json[@"streamingData"][@"adaptiveFormats"];
            NSString *bestURL = nil;
            NSInteger bestScore = -1;
            if ([formats isKindOfClass:[NSArray class]]) {
                for (NSDictionary *f in formats) {
                    if (![f isKindOfClass:[NSDictionary class]]) continue;
                    NSString *mime = ILString(f[@"mimeType"]) ?: @"";
                    NSString *url = ILString(f[@"url"]);
                    if (url.length == 0 || ![mime hasPrefix:@"audio/mp4"]) continue;
                    NSInteger itag = [f[@"itag"] integerValue];
                    NSInteger score = itag == 140 ? 3 : (itag == 139 ? 2 : 1);
                    if (score > bestScore) { bestScore = score; bestURL = url; }
                }
            }
            if (bestURL.length) {
                double expires = [json[@"streamingData"][@"expiresInSeconds"] doubleValue];
                [s.tube storeStreamURL:bestURL userAgent:c[@"ua"] expiresIn:expires forVideo:s.videoId];
                ILLog(@"resolve: %@ OK visitor=%lu url=%@", s.videoId, (unsigned long)visitor.length, bestURL);
                [s finishURL:[NSURL URLWithString:bestURL] userAgent:c[@"ua"] error:nil];
                return;
            }
            s.lastReason = ILTR(@"Поток без прямой аудиоссылки");
            [s runWithVisitor:visitor index:idx + 1];
            return;
        }
        NSString *reason = result[@"reason"];
        ILLog(@"resolve: %@ status=%@ reason=%@", s.videoId, st, reason);
        if (reason.length) s.lastReason = reason;
        [s runWithVisitor:visitor index:idx + 1];
    }];
}
@end

#pragma mark - InnerTube

@interface ILInnerTube () {
    NSURLSession *_session;
    NSMutableDictionary<NSString *, NSDictionary *> *_streamCache; // videoId -> {url, ua, expiry}
    NSMutableSet<NSString *> *_likedIds;
}
@property (nonatomic, copy) NSString *playerVisitor;
@property (nonatomic, copy, readwrite) NSString *cookie;
@property (nonatomic, copy, readwrite) NSString *visitorData;
@property (nonatomic, copy, readwrite) NSString *authUser;
@property (nonatomic, copy, readwrite) NSString *dataSyncId;
@property (nonatomic, copy) NSString *sapisid;
@end

@implementation ILInnerTube

+ (instancetype)shared {
    static ILInnerTube *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [ILInnerTube new]; });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        // Ephemeral + без cookie-jar: иначе NSURLSession шлёт cookie из WKWebView (после логина),
        // и sw.js_data/анонимные запросы получают visitor залогиненного аккаунта → googlevideo отдаёт 403.
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        cfg.timeoutIntervalForRequest = 20;
        cfg.timeoutIntervalForResource = 40;
        cfg.HTTPMaximumConnectionsPerHost = 6;
        cfg.HTTPShouldSetCookies = NO;
        cfg.HTTPCookieStorage = nil;
        cfg.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
        _session = [NSURLSession sessionWithConfiguration:cfg];
        _streamCache = [NSMutableDictionary dictionary];
        NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
        _cookie = [d stringForKey:@"il_cookie"] ?: @"";
        _visitorData = [d stringForKey:@"il_visitor"] ?: @"";
        _authUser = [d stringForKey:@"il_authUser"] ?: @"0";
        _dataSyncId = [d stringForKey:@"il_dataSyncId"] ?: @"";
        _accountName = [d stringForKey:@"il_accountName"] ?: @"";
        _accountEmail = [d stringForKey:@"il_accountEmail"] ?: @"";
        _accountThumb = [d stringForKey:@"il_accountThumb"] ?: @"";
        _sapisid = [self extractSapisidFromCookie:_cookie] ?: @"";
        _likedIds = [NSMutableSet setWithArray:[d arrayForKey:@"il_liked_ids"] ?: @[]];
    }
    return self;
}

- (BOOL)isLoggedIn {
    return self.cookie.length > 0 && self.sapisid.length > 0;
}

- (void)savePrefs {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:self.cookie ?: @"" forKey:@"il_cookie"];
    [d setObject:self.visitorData ?: @"" forKey:@"il_visitor"];
    [d setObject:self.authUser ?: @"0" forKey:@"il_authUser"];
    [d setObject:self.dataSyncId ?: @"" forKey:@"il_dataSyncId"];
    [d setObject:self.accountName ?: @"" forKey:@"il_accountName"];
    [d setObject:self.accountEmail ?: @"" forKey:@"il_accountEmail"];
    [d setObject:self.accountThumb ?: @"" forKey:@"il_accountThumb"];
    [d synchronize];
}

- (NSString *)extractSapisidFromCookie:(NSString *)cookie {
    if (cookie.length == 0) return nil;
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    for (NSString *part in [cookie componentsSeparatedByString:@";"]) {
        NSString *p = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSRange eq = [p rangeOfString:@"="];
        if (eq.location != NSNotFound && eq.location > 0) {
            map[[p substringToIndex:eq.location]] = [p substringFromIndex:eq.location + 1];
        }
    }
    for (NSString *name in @[@"SAPISID", @"__Secure-3PAPISID", @"__Secure-1PAPISID"]) {
        NSString *v = map[name];
        if (v.length) return v;
    }
    return nil;
}

- (NSString *)sapisidHashForOrigin:(NSString *)origin {
    long long t = (long long)[[NSDate date] timeIntervalSince1970];
    NSString *input = [NSString stringWithFormat:@"%lld %@ %@", t, self.sapisid, origin];
    NSData *data = [input dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:40];
    for (int i = 0; i < CC_SHA1_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
    return [NSString stringWithFormat:@"SAPISIDHASH %lld_%@", t, hex];
}

#pragma mark - Networking

- (NSDictionary *)webContextAuth:(BOOL)auth {
    NSMutableDictionary *client = [NSMutableDictionary dictionaryWithDictionary:@{
        @"clientName": @"WEB_REMIX", @"clientVersion": kWebRemixVersion, @"gl": @"US", @"hl": @"en"
    }];
    if (self.visitorData.length) client[@"visitorData"] = self.visitorData;
    NSMutableDictionary *ctx = [NSMutableDictionary dictionaryWithDictionary:@{@"client": client}];
    if (auth && self.isLoggedIn) {
        NSString *dsid = ILSanitizeDataSyncId(self.dataSyncId);
        if (dsid.length) ctx[@"user"] = @{@"lockedSafetyMode": @NO, @"onBehalfOfUser": dsid};
    }
    return ctx;
}

- (NSURLSessionDataTask *)postURL:(NSString *)urlString headers:(NSDictionary *)headers body:(NSDictionary *)body
                       completion:(void (^)(id json, NSInteger status, NSError *error))completion {
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) {
        if (completion) completion(nil, 0, [NSError errorWithDomain:@"iList" code:1 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Некорректный адрес")}]);
        return nil;
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 20;
    for (NSString *k in headers) [req setValue:headers[k] forHTTPHeaderField:k];
    if (!req.allHTTPHeaderFields[@"Content-Type"]) [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    NSError *jsonErr = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:body options:0 error:&jsonErr];
    if (!data) {
        if (completion) completion(nil, 0, jsonErr);
        return nil;
    }
    req.HTTPBody = data;
    NSURLSessionDataTask *task = [_session dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *resp, NSError *err) {
        NSInteger status = [resp isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id json = nil;
        if (d.length) json = [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL];
        NSError *outErr = nil;
        if (err) {
            if (err.code == NSURLErrorCancelled) return;
            outErr = err;
        } else if (status < 200 || status >= 300) {
            NSString *msg = [NSString stringWithFormat:ILTR(@"Ошибка сервера (HTTP %ld)"), (long)status];
            if (status == 401 || status == 403) msg = ILTR(@"Сессия аккаунта истекла. Войдите заново.");
            NSString *bodyText = d.length ? [[NSString alloc] initWithData:[d subdataWithRange:NSMakeRange(0, MIN(d.length, (NSUInteger)400))] encoding:NSUTF8StringEncoding] : @"";
            ILLog(@"http: %@ -> %ld body=%@", urlString, (long)status, bodyText);
            outErr = [NSError errorWithDomain:@"iList" code:status userInfo:@{NSLocalizedDescriptionKey: msg}];
        } else if (!json) {
            outErr = [NSError errorWithDomain:@"iList" code:2 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Пустой ответ сервера")}];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(json, status, outErr);
        });
    }];
    [task resume];
    return task;
}

- (NSString *)kindForBrowseId:(NSString *)browseId {
    if (![browseId isKindOfClass:[NSString class]]) return @"playlist";
    if ([browseId hasPrefix:@"MPRE"]) return @"album";
    if ([browseId hasPrefix:@"UC"]) return @"artist";
    if ([browseId hasPrefix:@"VL"]) return @"playlist";
    return @"playlist";
}

- (NSURLSessionDataTask *)getURL:(NSString *)urlString headers:(NSDictionary *)headers
                      completion:(void (^)(id json, NSInteger status, NSError *error))completion {
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) {
        if (completion) completion(nil, 0, [NSError errorWithDomain:@"iList" code:1 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Некорректный адрес")}]);
        return nil;
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 15;
    for (NSString *k in headers) [req setValue:headers[k] forHTTPHeaderField:k];
    NSURLSessionDataTask *task = [_session dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *resp, NSError *err) {
        NSInteger status = [resp isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        id json = d.length ? [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL] : nil;
        NSError *outErr = nil;
        if (err) {
            if (err.code == NSURLErrorCancelled) return;
            outErr = err;
        } else if (status < 200 || status >= 300) {
            outErr = [NSError errorWithDomain:@"iList" code:status userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:ILTR(@"Ошибка сервера (HTTP %ld)"), (long)status]}];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(json, status, outErr); });
    }];
    [task resume];
    return task;
}

- (NSDictionary *)webHeadersAuth:(BOOL)auth {
    NSMutableDictionary *h = [NSMutableDictionary dictionaryWithDictionary:@{
        @"X-Goog-Api-Format-Version": @"1",
        @"X-YouTube-Client-Name": @"67",
        @"X-YouTube-Client-Version": kWebRemixVersion,
        @"Origin": @"https://music.youtube.com",
        @"X-Origin": @"https://music.youtube.com",
        @"Referer": @"https://music.youtube.com/",
        @"User-Agent": kWebUA,
        @"Accept-Language": @"en-US,en;q=0.9",
    }];
    if (self.visitorData.length) h[@"X-Goog-Visitor-Id"] = self.visitorData;
    if (auth && self.isLoggedIn) {
        h[@"Cookie"] = self.cookie;
        h[@"X-Goog-AuthUser"] = self.authUser.length ? self.authUser : @"0";
        h[@"Authorization"] = [self sapisidHashForOrigin:@"https://music.youtube.com"];
    }
    return h;
}

- (NSURLSessionDataTask *)postMusicEndpoint:(NSString *)endpoint body:(NSDictionary *)body auth:(BOOL)auth
                                 completion:(void (^)(id json, NSError *error))completion {
    NSString *url = [NSString stringWithFormat:@"https://music.youtube.com/youtubei/v1/%@?prettyPrint=false", endpoint];
    return [self postURL:url headers:[self webHeadersAuth:auth] body:body completion:^(id json, NSInteger status, NSError *err) {
        if (completion) completion(json, err);
    }];
}

#pragma mark - Visitor data

- (void)fetchVisitorFromServiceWorker:(void (^)(NSString *visitor))completion {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://www.youtube.com/sw.js_data"]];
    req.timeoutInterval = 15;
    [req setValue:kWebUA forHTTPHeaderField:@"User-Agent"];
    [req setValue:@"application/json,text/plain,*/*" forHTTPHeaderField:@"Accept"];
    [req setValue:@"en-US,en;q=0.9" forHTTPHeaderField:@"Accept-Language"];
    [[_session dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSString *visitor = nil;
        if (data.length) {
            NSString *txt = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            NSRange r = [txt rangeOfString:@"["];
            if (r.location != NSNotFound) {
                NSString *jsonPart = [txt substringFromIndex:r.location];
                NSError *e = nil;
                id j = [NSJSONSerialization JSONObjectWithData:[jsonPart dataUsingEncoding:NSUTF8StringEncoding] options:0 error:&e];
                @try {
                    id v = j[0][2][0][0][13];
                    if ([v isKindOfClass:[NSString class]] && [v length] > 10) visitor = v;
                } @catch (NSException *ex) { visitor = nil; }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(visitor);
        });
    }] resume];
}

- (void)fetchFreshVisitorDataWithCompletion:(void (^)(NSString *visitor))completion {
    [self fetchVisitorFromServiceWorker:^(NSString *visitor) {
        if (visitor.length) {
            self.visitorData = visitor;
            [self savePrefs];
        }
        if (completion) completion(visitor);
    }];
}

// Анонимный visitor только для VISIONOS-плеера: visitor из залогиненной страницы даёт URL, которые отдают 403
- (void)fetchAnonymousVisitorWithCompletion:(void (^)(NSString *visitor))completion {
    [self fetchVisitorFromServiceWorker:completion];
}

- (void)ensureVisitorWithCompletion:(void (^)(NSString *visitor))completion {
    if (self.visitorData.length > 20) { if (completion) completion(self.visitorData); return; }
    [self fetchFreshVisitorDataWithCompletion:completion];
}

#pragma mark - Parsing

- (ILTrack *)trackFromResponsiveItem:(NSDictionary *)it {
    if (![it isKindOfClass:[NSDictionary class]]) return nil;
    NSArray *cols = it[@"flexColumns"];
    if (![cols isKindOfClass:[NSArray class]] || cols.count == 0) return nil;
    NSDictionary *c0 = cols[0][@"musicResponsiveListItemFlexColumnRenderer"];
    NSString *title = ILRunsText(c0[@"text"]);
    if (title.length == 0) return nil;
    NSString *videoId = ILString(it[@"playlistItemData"][@"videoId"]);
    if (videoId.length != 11) {
        videoId = ILString(it[@"overlay"][@"musicItemThumbnailOverlayRenderer"][@"content"][@"musicPlayButtonRenderer"][@"playNavigationEndpoint"][@"watchEndpoint"][@"videoId"]);
    }
    if (videoId.length != 11) {
        id runs = c0[@"text"][@"runs"];
        if ([runs isKindOfClass:[NSArray class]]) {
            for (NSDictionary *r in runs) {
                NSString *v = ILString(r[@"navigationEndpoint"][@"watchEndpoint"][@"videoId"]);
                if (v.length == 11) { videoId = v; break; }
                NSString *u = ILString(r[@"navigationEndpoint"][@"urlEndpoint"][@"url"]);
                if ([u containsString:@"v="]) {
                    NSArray *comp = [[u componentsSeparatedByString:@"v="] lastObject] ? [u componentsSeparatedByString:@"v="] : nil;
                    NSString *cand = comp.lastObject;
                    if (cand.length >= 11) { videoId = [cand substringToIndex:11]; break; }
                }
            }
        }
    }
    if (videoId.length != 11) return nil;

    NSInteger duration = 0;
    NSMutableArray<NSString *> *artistTokens = [NSMutableArray array];
    if (cols.count > 1) {
        NSDictionary *c1 = cols[1][@"musicResponsiveListItemFlexColumnRenderer"];
        for (NSString *tok in ILRunTexts(c1[@"text"])) {
            NSString *t = [tok stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (t.length == 0 || [t isEqualToString:@"•"] || [t isEqualToString:@"·"] || [t isEqualToString:@"-"]) continue;
            NSInteger sec = ILParseTimeToken(t);
            if (sec >= 0) { if (duration == 0) duration = sec; continue; }
            if (ILIsTypeToken(t)) continue;
            if (ILIsNoiseToken(t)) continue;
            [artistTokens addObject:t];
        }
    }
    if (duration == 0) {
        NSArray *fixed = it[@"fixedColumns"];
        if ([fixed isKindOfClass:[NSArray class]]) {
            for (NSDictionary *fc in fixed) {
                NSDictionary *r = fc[@"musicResponsiveListItemFixedColumnRenderer"];
                NSString *t = ILRunsText(r[@"text"]);
                NSInteger sec = t ? ILParseTimeToken(t) : -1;
                if (sec >= 0) { duration = sec; break; }
            }
        }
    }
    NSString *artist = [artistTokens componentsJoinedByString:@" · "];
    if (artist.length == 0) artist = @"YouTube Music";
    ILTrack *track = [ILTrack trackWithVideoId:videoId title:title artist:artist duration:duration];
    if (cols.count > 2) {
        NSDictionary *c2 = cols[2][@"musicResponsiveListItemFlexColumnRenderer"];
        for (NSString *tok in ILRunTexts(c2[@"text"])) {
            NSString *t = [tok stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (t.length == 0 || [t isEqualToString:@"•"] || ILIsTypeToken(t) || ILIsNoiseToken(t) || ILParseTimeToken(t) >= 0) continue;
            if (track.album.length == 0) track.album = t;
        }
    }
    track.setVideoId = ILString(it[@"playlistItemData"][@"playlistSetVideoId"]) ?: @"";
    return track;
}

- (NSString *)cleanSubtitle:(NSString *)sub {
    if (sub.length == 0) return @"";
    NSMutableArray *keep = [NSMutableArray array];
    for (NSString *raw in [sub componentsSeparatedByString:@"•"]) {
        NSString *t = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length == 0 || ILIsTypeToken(t) || ILIsNoiseToken(t)) continue;
        if (ILParseTimeToken(t) >= 0) continue;
        [keep addObject:t];
    }
    return [keep componentsJoinedByString:@" · "];
}

- (ILPlaylist *)playlistFromTwoRow:(NSDictionary *)it {
    if (![it isKindOfClass:[NSDictionary class]]) return nil;
    NSString *browseId = ILString(it[@"navigationEndpoint"][@"browseEndpoint"][@"browseId"]);
    NSString *title = ILRunsText(it[@"title"]);
    if (browseId.length == 0) {
        id runs = it[@"title"][@"runs"];
        if ([runs isKindOfClass:[NSArray class]] && [runs count]) {
            browseId = ILString(runs[0][@"navigationEndpoint"][@"browseEndpoint"][@"browseId"]);
        }
    }
    if (browseId.length == 0 || ![browseId hasPrefix:@"VL"] || title.length == 0) return nil;
    ILPlaylist *p = [ILPlaylist new];
    p.browseId = browseId;
    p.playlistId = [browseId hasPrefix:@"VL"] ? [browseId substringFromIndex:2] : browseId;
    p.title = title;
    NSString *sub = ILRunsText(it[@"subtitle"]) ?: @"";
    p.author = [self cleanSubtitle:sub];
    NSArray *thumbs = it[@"thumbnailRenderer"][@"musicThumbnailRenderer"][@"thumbnail"][@"thumbnails"];
    if ([thumbs isKindOfClass:[NSArray class]] && thumbs.count) {
        p.coverURLString = ILString([thumbs.lastObject isKindOfClass:[NSDictionary class]] ? thumbs.lastObject[@"url"] : nil) ?: @"";
    }
    return p;
}

#pragma mark - Auth

- (NSMutableDictionary *)accountMenuBodyAuth:(BOOL)auth {
    return [NSMutableDictionary dictionaryWithDictionary:@{@"context": [self webContextAuth:auth]}];
}

- (void)parseAccountMenu:(id)json intoInfo:(ILAccountInfo *)info {
    NSDictionary *header = ILFindFirst(json, @"activeAccountHeaderRenderer");
    if (![header isKindOfClass:[NSDictionary class]]) return;
    info.name = ILRunsText(header[@"accountName"]) ?: @"";
    info.email = ILRunsText(header[@"email"]) ?: @"";
    NSArray *thumbs = header[@"accountPhoto"][@"thumbnails"];
    if ([thumbs isKindOfClass:[NSArray class]] && thumbs.count) {
        id last = thumbs.lastObject;
        if ([last isKindOfClass:[NSDictionary class]]) info.thumbnailURLString = ILString(last[@"url"]) ?: @"";
    }
}

- (void)loginWithCookie:(NSString *)cookie visitorData:(NSString *)visitorData dataSyncId:(NSString *)dataSyncId authUser:(NSString *)authUser
             completion:(void (^)(ILAccountInfo *info, NSError *error))completion {
    NSString *cookieClean = [cookie stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *sapisid = [self extractSapisidFromCookie:cookieClean];
    if (cookieClean.length == 0 || sapisid.length == 0) {
        if (completion) completion(nil, [NSError errorWithDomain:@"iList" code:10 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"В cookie нет данных авторизации")}]);
        return;
    }
    self.cookie = cookieClean;
    self.sapisid = sapisid;
    if (visitorData.length > 10) self.visitorData = visitorData;
    self.dataSyncId = ILSanitizeDataSyncId(dataSyncId ?: @"");
    self.authUser = authUser.length ? authUser : @"0";
    [self savePrefs];
    ILLog(@"auth: validate cookieLen=%lu sapisid=%d dataSyncId=%@ authUser=%@ visitor=%lu",
          (unsigned long)cookieClean.length, sapisid.length > 0, dataSyncId ?: @"", self.authUser, (unsigned long)self.visitorData.length);
    [self fetchAccountInfoWithCompletion:^(ILAccountInfo *info, NSError *error) {
        ILLog(@"auth: account_menu info=%@ err=%@", info.name, error ? [NSString stringWithFormat:@"%@ (%ld)", error.localizedDescription, (long)error.code] : @"nil");
        if (info && info.name.length) {
            self.accountName = info.name ?: @"";
            self.accountEmail = info.email ?: @"";
            self.accountThumb = info.thumbnailURLString ?: @"";
            [self savePrefs];
            [[NSUserDefaults standardUserDefaults] setObject:@"" forKey:@"il_cached_playlists"];
            [[NSNotificationCenter defaultCenter] postNotificationName:ILAuthChangedNotification object:nil];
            [self refreshLikedWithCompletion:^(NSError *e) {}];
            if (completion) completion(info, nil);
        } else {
            // rollback
            self.cookie = @""; self.sapisid = @""; self.dataSyncId = @"";
            [self savePrefs];
            NSError *e = error ?: [NSError errorWithDomain:@"iList" code:11 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Не удалось проверить вход в аккаунт")}];
            if (completion) completion(nil, e);
        }
    }];
}

- (void)fetchAccountInfoWithCompletion:(void (^)(ILAccountInfo *info, NSError *error))completion {
    if (!self.isLoggedIn) {
        if (completion) completion(nil, [NSError errorWithDomain:@"iList" code:401 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Вход не выполнен")}]);
        return;
    }
    NSDictionary *body = @{@"context": [self webContextAuth:YES]};
    [self postMusicEndpoint:@"account/account_menu" body:body auth:YES completion:^(id json, NSError *err) {
        if (err) { if (completion) completion(nil, err); return; }
        ILAccountInfo *info = [ILAccountInfo new];
        [self parseAccountMenu:json intoInfo:info];
        if (info.name.length == 0) {
            if (completion) completion(nil, [NSError errorWithDomain:@"iList" code:12 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Аккаунт не найден в ответе")}]);
            return;
        }
        if (completion) completion(info, nil);
    }];
}

- (void)logout {
    self.cookie = @""; self.sapisid = @""; self.dataSyncId = @""; self.authUser = @"0";
    self.accountName = @""; self.accountEmail = @""; self.accountThumb = @"";
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:@"" forKey:@"il_cached_playlists"];
    [d removeObjectForKey:@"il_liked_ids"];
    [_likedIds removeAllObjects];
    [self savePrefs];
    [[NSNotificationCenter defaultCenter] postNotificationName:ILLikesChangedNotification object:nil];
    [[NSNotificationCenter defaultCenter] postNotificationName:ILAuthChangedNotification object:nil];
}

#pragma mark - Home

- (NSString *)russianChipTitle:(NSString *)title {
    if (ILLanguageIsEnglish()) return title ?: @"";
    static NSDictionary *map;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = @{@"energize": ILTR(@"Заряд энергии"), @"relax": ILTR(@"Релакс"), @"feel good": ILTR(@"Хорошее настроение"),
                @"workout": ILTR(@"Тренировка"), @"commute": ILTR(@"В дороге"), @"party": ILTR(@"Вечеринка"),
                @"focus": ILTR(@"Концентрация"), @"sad": ILTR(@"Грусть"), @"romance": ILTR(@"Романтика"), @"sleep": ILTR(@"Сон"),
                @"all hits": ILTR(@"Хиты"), @"quick picks": ILTR(@"Быстрый выбор"), @"listen again": ILTR(@"Слушать снова"),
                @"forgot songs": ILTR(@"Забытые песни"), @"replay": ILTR(@"Повторить"), @"mixed for you": ILTR(@"Миксы для вас"),
                @"moods & genres": ILTR(@"Настроения и жанры"), @"new releases": ILTR(@"Новинки"), @"charts": ILTR(@"Чарты")};
    });
    NSString *v = map[title.lowercaseString];
    return v ?: title;
}

- (ILHomeItem *)homeItemFromDict:(NSDictionary *)it {
    if (![it isKindOfClass:[NSDictionary class]]) return nil;
    NSDictionary *two = it[@"musicTwoRowItemRenderer"];
    if ([two isKindOfClass:[NSDictionary class]]) {
        NSString *title = ILRunsText(two[@"title"]);
        if (title.length == 0) return nil;
        ILHomeItem *item = [ILHomeItem new];
        item.title = title;
        item.subtitle = ILRunsText(two[@"subtitle"]) ?: @"";
        NSArray *thumbs = two[@"thumbnailRenderer"][@"musicThumbnailRenderer"][@"thumbnail"][@"thumbnails"];
        if ([thumbs isKindOfClass:[NSArray class]] && thumbs.count) {
            id last = thumbs.lastObject;
            if ([last isKindOfClass:[NSDictionary class]]) item.coverURLString = ILString(last[@"url"]) ?: @"";
        }
        NSString *browse = ILString(two[@"navigationEndpoint"][@"browseEndpoint"][@"browseId"]);
        if (browse.length == 0) {
            id runs = two[@"title"][@"runs"];
            if ([runs isKindOfClass:[NSArray class]]) {
                for (NSDictionary *r in runs) {
                    NSString *b = ILString(r[@"navigationEndpoint"][@"browseEndpoint"][@"browseId"]);
                    if (b.length) { browse = b; break; }
                }
            }
        }
        item.browseId = browse ?: @"";
        item.kind = [self kindForBrowseId:item.browseId];
        if (item.browseId.length == 0) {
            NSString *vid = ILString(two[@"navigationEndpoint"][@"watchEndpoint"][@"videoId"]);
            if (vid.length == 0) {
                id runs = two[@"title"][@"runs"];
                if ([runs isKindOfClass:[NSArray class]]) {
                    for (NSDictionary *r in runs) {
                        NSString *v = ILString(r[@"navigationEndpoint"][@"watchEndpoint"][@"videoId"]);
                        if (v.length == 11) { vid = v; break; }
                    }
                }
            }
            item.videoId = vid ?: @"";
            item.kind = @"track";
            if (item.videoId.length != 11) return nil;
        }
        return item;
    }
    NSDictionary *resp = it[@"musicResponsiveListItemRenderer"];
    if ([resp isKindOfClass:[NSDictionary class]]) {
        ILTrack *t = [self trackFromResponsiveItem:resp];
        if (!t) return nil;
        ILHomeItem *item = [ILHomeItem new];
        item.title = t.title;
        item.subtitle = t.artist;
        item.videoId = t.videoId;
        item.browseId = @"";
        item.kind = @"track";
        item.coverURLString = @"";
        return item;
    }
    return nil;
}

- (void)fetchHomeWithParams:(NSString *)params completion:(void (^)(ILHomeData *data, NSError *error))completion {
    BOOL auth = self.isLoggedIn;
    [self ensureVisitorWithCompletion:^(NSString *visitor) {
        NSMutableDictionary *body = [NSMutableDictionary dictionary];
        body[@"context"] = [self webContextAuth:auth];
        body[@"browseId"] = @"FEmusic_home";
        if (params.length) body[@"params"] = params;
        [self postMusicEndpoint:@"browse" body:body auth:auth completion:^(id json, NSError *err) {
            if (err) { if (completion) completion(nil, err); return; }
            ILHomeData *data = [ILHomeData new];
            NSMutableArray *chips = [NSMutableArray array];
            NSDictionary *chipCloud = ILFindFirst(json, @"chipCloudRenderer");
            if ([chipCloud isKindOfClass:[NSDictionary class]]) {
                NSArray *arr = chipCloud[@"chips"];
                if ([arr isKindOfClass:[NSArray class]]) {
                    for (NSDictionary *c in arr) {
                        NSDictionary *r = c[@"chipCloudChipRenderer"];
                        if (![r isKindOfClass:[NSDictionary class]]) continue;
                        NSString *t = ILRunsText(r[@"text"]);
                        NSString *p = ILString(r[@"navigationEndpoint"][@"browseEndpoint"][@"params"]);
                        if (t.length == 0 || p.length == 0) continue;
                        ILHomeChip *chip = [ILHomeChip new];
                        chip.title = [self russianChipTitle:t];
                        chip.params = p;
                        [chips addObject:chip];
                    }
                }
            }
            data.chips = chips;

            NSMutableArray *shelves = [NSMutableArray array];
            NSDictionary *sectionList = ILFindFirst(json, @"sectionListRenderer");
            NSArray *sections = [sectionList isKindOfClass:[NSDictionary class]] ? sectionList[@"contents"] : nil;
            if (![sections isKindOfClass:[NSArray class]]) sections = @[];
            for (NSDictionary *sec in sections) {
                if (![sec isKindOfClass:[NSDictionary class]]) continue;
                NSDictionary *shelf = sec[@"musicCarouselShelfRenderer"];
                NSString *title = nil, *strapline = nil;
                NSArray *itemsArr = nil;
                if ([shelf isKindOfClass:[NSDictionary class]]) {
                    NSDictionary *hdr = shelf[@"header"][@"musicCarouselShelfBasicHeaderRenderer"];
                    if ([hdr isKindOfClass:[NSDictionary class]]) {
                        title = ILRunsText(hdr[@"title"]);
                        strapline = ILRunsText(hdr[@"strapline"]);
                    }
                    itemsArr = shelf[@"contents"];
                } else if ([sec[@"musicShelfRenderer"] isKindOfClass:[NSDictionary class]]) {
                    shelf = sec[@"musicShelfRenderer"];
                    title = ILRunsText(shelf[@"title"]);
                    strapline = ILRunsText(shelf[@"subtitle"]);
                    itemsArr = shelf[@"contents"];
                }
                if (![itemsArr isKindOfClass:[NSArray class]] || itemsArr.count == 0) continue;
                NSMutableArray<ILHomeItem *> *items = [NSMutableArray array];
                for (NSDictionary *it in itemsArr) {
                    ILHomeItem *item = [self homeItemFromDict:it];
                    if (item) [items addObject:item];
                }
                if (items.count == 0) continue;
                ILHomeShelf *s = [ILHomeShelf new];
                s.title = [self russianChipTitle:title ?: ILTR(@"Для вас")];
                s.strapline = strapline ?: @"";
                s.items = items;
                [shelves addObject:s];
            }
            data.shelves = shelves;
            if (completion) completion(data, nil);
        }];
    }];
}

#pragma mark - Search

- (void)searchAll:(NSString *)query completion:(void (^)(NSArray<ILTrack *> *tracks, NSArray<ILHomeItem *> *cards, NSError *error))completion {
    NSString *q = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length == 0) { if (completion) completion(@[], @[], nil); return; }
    [self ensureVisitorWithCompletion:^(NSString *visitor) {
        NSDictionary *body = @{@"context": [self webContextAuth:NO], @"query": q};
        [self postMusicEndpoint:@"search" body:body auth:NO completion:^(id json, NSError *err) {
            if (err) { if (completion) completion(nil, nil, err); return; }
            NSMutableArray *tracks = [NSMutableArray array];
            NSMutableSet *seen = [NSMutableSet set];
            for (NSDictionary *it in ILFindAll(json, @"musicResponsiveListItemRenderer")) {
                ILTrack *t = [self trackFromResponsiveItem:it];
                if (t && ![seen containsObject:t.videoId]) { [seen addObject:t.videoId]; [tracks addObject:t]; }
            }
            NSMutableArray *cards = [NSMutableArray array];
            NSMutableSet *seenCards = [NSMutableSet set];
            for (NSDictionary *it in ILFindAll(json, @"musicTwoRowItemRenderer")) {
                ILHomeItem *item = [self homeItemFromDict:@{@"musicTwoRowItemRenderer": it}];
                if (!item) continue;
                NSString *key = item.browseId.length ? item.browseId : item.videoId;
                if (key.length == 0 || [seenCards containsObject:key]) continue;
                [seenCards addObject:key];
                [cards addObject:item];
            }
            if (completion) completion(tracks, cards, nil);
        }];
    }];
}

- (void)search:(NSString *)query completion:(void (^)(NSArray<ILTrack *> *tracks, NSError *error))completion {
    [self searchAll:query completion:^(NSArray<ILTrack *> *tracks, NSArray<ILHomeItem *> *cards, NSError *error) {
        if (completion) completion(tracks, error);
    }];
}

- (void)suggestionsForQuery:(NSString *)query completion:(void (^)(NSArray<NSString *> *items))completion {
    NSString *q = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length == 0) { if (completion) completion(@[]); return; }
    NSString *url = [NSString stringWithFormat:@"https://suggestqueries.google.com/complete/search?client=firefox&ds=yt&q=%@", ILURLEncode(q)];
    [self getURL:url headers:@{@"User-Agent": kWebUA} completion:^(id json, NSInteger status, NSError *error) {
        NSMutableArray *out = [NSMutableArray array];
        if ([json isKindOfClass:[NSArray class]] && [json count] > 1 && [json[1] isKindOfClass:[NSArray class]]) {
            for (id s in json[1]) if ([s isKindOfClass:[NSString class]] && [s length]) [out addObject:s];
        }
        if (completion) completion(out);
    }];
}

#pragma mark - Artist / Radio / Lyrics

- (void)fetchArtist:(NSString *)browseId completion:(void (^)(ILArtistPage *page, NSError *error))completion {
    if (browseId.length == 0) {
        if (completion) completion(nil, [NSError errorWithDomain:@"iList" code:40 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Неверный исполнитель")}]);
        return;
    }
    BOOL auth = self.isLoggedIn;
    [self ensureVisitorWithCompletion:^(NSString *visitor) {
        NSDictionary *body = @{@"context": [self webContextAuth:auth], @"browseId": browseId};
        [self postMusicEndpoint:@"browse" body:body auth:auth completion:^(id json, NSError *err) {
            if (err) { if (completion) completion(nil, err); return; }
            ILArtistPage *page = [ILArtistPage new];
            NSDictionary *hdr = ILFindFirst(json, @"musicImmersiveHeaderRenderer");
            if (![hdr isKindOfClass:[NSDictionary class]]) hdr = ILFindFirst(json, @"musicVisualHeaderRenderer");
            if (![hdr isKindOfClass:[NSDictionary class]]) hdr = ILFindFirst(json, @"musicHeaderRenderer");
            if ([hdr isKindOfClass:[NSDictionary class]]) {
                page.name = ILRunsText(hdr[@"title"]) ?: @"";
                page.desc = ILRunsText(hdr[@"description"]) ?: @"";
                page.thumbURL = ILPickThumbURL(ILFindFirst(hdr[@"thumbnail"], @"thumbnails")) ?: @"";
            }
            NSArray *shelves = ILFindAll(json, @"musicShelfRenderer");
            NSMutableArray<ILTrack *> *top = [NSMutableArray array];
            if ([shelves isKindOfClass:[NSArray class]] && shelves.count) {
                id firstShelf = shelves.firstObject;
                if ([firstShelf isKindOfClass:[NSDictionary class]]) {
                    NSArray *contents = firstShelf[@"contents"];
                    if ([contents isKindOfClass:[NSArray class]]) {
                        for (NSDictionary *c in contents) {
                            NSDictionary *it = c[@"musicResponsiveListItemRenderer"];
                            if (![it isKindOfClass:[NSDictionary class]]) continue;
                            ILTrack *t = [self trackFromResponsiveItem:it];
                            if (t) [top addObject:t];
                        }
                    }
                }
            }
            page.topTracks = top;
            NSMutableArray *outShelves = [NSMutableArray array];
            for (NSDictionary *sh in ILFindAll(json, @"musicCarouselShelfRenderer")) {
                if (![sh isKindOfClass:[NSDictionary class]]) continue;
                NSDictionary *h = sh[@"header"][@"musicCarouselShelfBasicHeaderRenderer"];
                NSString *title = [h isKindOfClass:[NSDictionary class]] ? ILRunsText(h[@"title"]) : nil;
                NSArray *contents = sh[@"contents"];
                if (![contents isKindOfClass:[NSArray class]] || contents.count == 0) continue;
                NSMutableArray *items = [NSMutableArray array];
                for (NSDictionary *c in contents) {
                    if (![c isKindOfClass:[NSDictionary class]]) continue;
                    ILHomeItem *item = [self homeItemFromDict:c];
                    if (item) [items addObject:item];
                }
                if (items.count == 0) continue;
                ILHomeShelf *s = [ILHomeShelf new];
                s.title = [self russianChipTitle:title ?: ILTR(@"Ещё")];
                s.strapline = @"";
                s.items = items;
                [outShelves addObject:s];
            }
            page.shelves = outShelves;
            if (completion) completion(page, nil);
        }];
    }];
}

- (void)fetchRadioForVideo:(NSString *)videoId completion:(void (^)(NSArray<ILTrack *> *tracks, NSError *error))completion {
    if (videoId.length != 11) {
        if (completion) completion(nil, [NSError errorWithDomain:@"iList" code:41 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Неверный трек")}]);
        return;
    }
    BOOL auth = self.isLoggedIn;
    [self ensureVisitorWithCompletion:^(NSString *visitor) {
        NSDictionary *body = @{@"context": [self webContextAuth:auth], @"videoId": videoId,
                               @"playlistId": [@"RDAMVM" stringByAppendingString:videoId]};
        [self postMusicEndpoint:@"next" body:body auth:auth completion:^(id json, NSError *err) {
            if (err) { if (completion) completion(nil, err); return; }
            NSMutableArray *tracks = [NSMutableArray array];
            NSDictionary *panel = ILFindFirst(json, @"playlistPanelRenderer");
            NSArray *contents = [panel isKindOfClass:[NSDictionary class]] ? panel[@"contents"] : nil;
            if ([contents isKindOfClass:[NSArray class]]) {
                for (NSDictionary *c in contents) {
                    if (![c isKindOfClass:[NSDictionary class]]) continue;
                    NSDictionary *pv = c[@"playlistPanelVideoRenderer"];
                    if (![pv isKindOfClass:[NSDictionary class]]) continue;
                    NSString *vid = ILString(pv[@"videoId"]);
                    NSString *title = ILRunsText(pv[@"title"]);
                    if (vid.length != 11 || title.length == 0) continue;
                    NSString *byline = ILRunsText(pv[@"longBylineText"]) ?: ILRunsText(pv[@"shortBylineText"]) ?: @"";
                    NSMutableArray *tokens = [NSMutableArray array];
                    for (NSString *p in [byline componentsSeparatedByString:@" • "]) {
                        NSString *t = [p stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                        if (t.length) [tokens addObject:t];
                    }
                    NSString *artist = tokens.count > 0 ? tokens[0] : @"YouTube Music";
                    NSString *album = @"";
                    NSInteger year = 0;
                    if (tokens.count > 1) {
                        NSString *t1 = tokens[1];
                        if (t1.length == 4 && [t1 integerValue] > 1800) { year = [t1 integerValue]; }
                        else {
                            album = t1;
                            if (tokens.count > 2 && [tokens[2] length] == 4 && [tokens[2] integerValue] > 1800) year = [tokens[2] integerValue];
                        }
                    }
                    NSInteger dur = ILParseTimeToken(ILRunsText(pv[@"lengthText"]) ?: @"");
                    ILTrack *t = [ILTrack trackWithVideoId:vid title:title artist:artist duration:dur >= 0 ? dur : 0];
                    t.album = album; t.year = year;
                    [tracks addObject:t];
                }
            }
            if (completion) completion(tracks, tracks.count ? nil : [NSError errorWithDomain:@"iList" code:42 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Радио недоступно")}]);
        }];
    }];
}

- (void)fetchLyricsForTitle:(NSString *)title artist:(NSString *)artist duration:(NSInteger)duration
                 completion:(void (^)(NSDictionary *result, NSError *error))completion {
    NSString *cleanTitle = title ?: @"";
    NSArray *artistParts = [(artist ?: @"") componentsSeparatedByString:@" · "];
    NSString *cleanArtist = artistParts.firstObject ?: @"";
    NSString *q = [NSString stringWithFormat:@"%@ %@", cleanTitle, cleanArtist];
    NSString *url = [NSString stringWithFormat:@"https://lrclib.net/api/search?q=%@", ILURLEncode(q)];
    [self getURL:url headers:@{@"User-Agent": @"iList/0.1 (iOS 12 music client)"} completion:^(id json, NSInteger status, NSError *error) {
        if (error) { if (completion) completion(nil, error); return; }
        if (![json isKindOfClass:[NSArray class]] || [json count] == 0) {
            if (completion) completion(nil, [NSError errorWithDomain:@"iList" code:43 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Текст не найден")}]);
            return;
        }
        NSDictionary *best = nil;
        NSInteger bestScore = -1000000;
        for (NSDictionary *r in json) {
            if (![r isKindOfClass:[NSDictionary class]]) continue;
            NSString *pl = ILString(r[@"plainLyrics"]);
            NSString *sl = ILString(r[@"syncedLyrics"]);
            if (pl.length == 0 && sl.length == 0) continue;
            NSInteger score = 0;
            if (sl.length > 0) score += 40;
            NSString *rt = [ILString(r[@"trackName"]) ?: @"" lowercaseString];
            NSString *ra = [ILString(r[@"artistName"]) ?: @"" lowercaseString];
            if ([rt containsString:[cleanTitle lowercaseString]] || [[cleanTitle lowercaseString] containsString:rt]) score += 30;
            if (ra.length && [[cleanArtist lowercaseString] containsString:ra]) score += 25;
            if (duration > 0 && [r[@"duration"] isKindOfClass:[NSNumber class]]) {
                NSInteger diff = labs((long)([r[@"duration"] doubleValue] - duration));
                if (diff < 5) score += 30; else if (diff < 20) score += 10; else if (diff > 60) score -= 30;
            }
            if (score > bestScore) { bestScore = score; best = r; }
        }
        if (best) { if (completion) completion(best, nil); }
        else if (completion) completion(nil, [NSError errorWithDomain:@"iList" code:43 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Текст не найден")}]);
    }];
}

#pragma mark - Likes

- (NSMutableSet *)likedSet {
    return _likedIds;
}

- (BOOL)isVideoLiked:(NSString *)videoId {
    return videoId.length == 11 ? [[self likedSet] containsObject:videoId] : NO;
}

- (void)saveLikedSet {
    [[NSUserDefaults standardUserDefaults] setObject:[[self likedSet] allObjects] forKey:@"il_liked_ids"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)refreshLikedWithCompletion:(void (^)(NSError *error))completion {
    if (!self.isLoggedIn) {
        if (completion) completion(nil);
        return;
    }
    ILPlaylist *liked = [ILPlaylist new];
    liked.browseId = @"VLLM"; liked.playlistId = @"LM"; liked.title = ILTR(@"Мне нравится"); liked.isLiked = YES;
    [self browsePlaylist:liked completion:^(ILPlaylist *full, NSArray<ILTrack *> *tracks, NSError *error) {
        if (!error && tracks) {
            NSMutableSet *set = [self likedSet];
            [set removeAllObjects];
            for (ILTrack *t in tracks) if (t.videoId.length == 11) [set addObject:t.videoId];
            [self saveLikedSet];
            [[NSNotificationCenter defaultCenter] postNotificationName:ILLikesChangedNotification object:nil];
        }
        if (completion) completion(error);
    }];
}

- (void)setLiked:(BOOL)liked forVideo:(NSString *)videoId completion:(void (^)(NSError *error))completion {
    if (!self.isLoggedIn) {
        if (completion) completion([NSError errorWithDomain:@"iList" code:401 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Войдите в аккаунт, чтобы ставить лайки")}]);
        return;
    }
    if (videoId.length != 11) {
        if (completion) completion([NSError errorWithDomain:@"iList" code:44 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Неверный трек")}]);
        return;
    }
    NSString *endpoint = liked ? @"like/like" : @"like/removelike";
    NSDictionary *body = @{@"context": [self webContextAuth:YES], @"target": @{@"videoId": videoId}};
    [self postMusicEndpoint:endpoint body:body auth:YES completion:^(id json, NSError *err) {
        if (err) { if (completion) completion(err); return; }
        NSMutableSet *set = [self likedSet];
        if (liked) [set addObject:videoId]; else [set removeObject:videoId];
        [self saveLikedSet];
        [[NSNotificationCenter defaultCenter] postNotificationName:ILLikesChangedNotification object:nil];
        if (completion) completion(nil);
    }];
}

#pragma mark - Playlist mutations

- (void)createPlaylistWithTitle:(NSString *)title videoIds:(NSArray<NSString *> *)videoIds
                     completion:(void (^)(ILPlaylist *playlist, NSError *error))completion {
    if (!self.isLoggedIn) {
        if (completion) completion(nil, [NSError errorWithDomain:@"iList" code:401 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Войдите в аккаунт")}]);
        return;
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionaryWithDictionary:@{@"context": [self webContextAuth:YES], @"title": title ?: @"", @"privacyStatus": @"PRIVATE"}];
    if (videoIds.count) body[@"videoIds"] = videoIds;
    [self postMusicEndpoint:@"playlist/create" body:body auth:YES completion:^(id json, NSError *err) {
        if (err) { if (completion) completion(nil, err); return; }
        NSString *pid = ILString(json[@"playlistId"]);
        if (pid.length == 0) pid = ILString(json[@"responseContext"][@"playlistId"]);
        if (pid.length == 0) {
            // some responses nest playlistId deeper
            NSDictionary *found = ILFindFirst(json, @"playlistId");
            if ([found isKindOfClass:[NSString class]]) pid = (NSString *)found;
        }
        if (pid.length == 0) {
            if (completion) completion(nil, [NSError errorWithDomain:@"iList" code:45 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Плейлист создан, но id не получен")}]);
            return;
        }
        ILPlaylist *p = [ILPlaylist new];
        p.playlistId = [pid hasPrefix:@"VL"] ? [pid substringFromIndex:2] : pid;
        p.browseId = [pid hasPrefix:@"VL"] ? pid : [@"VL" stringByAppendingString:pid];
        p.title = title ?: @"";
        p.author = self.accountName ?: @"";
        [[NSNotificationCenter defaultCenter] postNotificationName:ILPlaylistsChangedNotification object:nil];
        if (completion) completion(p, nil);
    }];
}

- (void)editPlaylist:(ILPlaylist *)playlist actions:(NSArray *)actions completion:(void (^)(NSError *error))completion {
    if (!self.isLoggedIn) {
        if (completion) completion([NSError errorWithDomain:@"iList" code:401 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Войдите в аккаунт")}]);
        return;
    }
    NSString *pid = playlist.playlistId;
    if ([pid hasPrefix:@"VL"]) pid = [pid substringFromIndex:2];
    NSDictionary *body = @{@"context": [self webContextAuth:YES], @"playlistId": pid, @"actions": actions ?: @[]};
    [self postMusicEndpoint:@"browse/edit_playlist" body:body auth:YES completion:^(id json, NSError *err) {
        if (!err) [[NSNotificationCenter defaultCenter] postNotificationName:ILPlaylistsChangedNotification object:nil];
        if (completion) completion(err);
    }];
}

- (void)addVideo:(NSString *)videoId toPlaylist:(ILPlaylist *)playlist completion:(void (^)(NSError *error))completion {
    if (videoId.length != 11) {
        if (completion) completion([NSError errorWithDomain:@"iList" code:44 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Неверный трек")}]);
        return;
    }
    [self editPlaylist:playlist actions:@[@{@"action": @"ACTION_ADD_VIDEO", @"addedVideoId": videoId}] completion:completion];
}

- (void)removeTrack:(ILTrack *)track fromPlaylist:(ILPlaylist *)playlist completion:(void (^)(NSError *error))completion {
    if (track.setVideoId.length == 0) {
        if (completion) completion([NSError errorWithDomain:@"iList" code:46 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Не удалось определить позицию трека в плейлисте")}]);
        return;
    }
    NSDictionary *act = @{@"action": @"ACTION_REMOVE_VIDEO", @"setVideoId": track.setVideoId, @"removedVideoId": track.videoId ?: @""};
    [self editPlaylist:playlist actions:@[act] completion:completion];
}

- (void)renamePlaylist:(ILPlaylist *)playlist title:(NSString *)title completion:(void (^)(NSError *error))completion {
    [self editPlaylist:playlist actions:@[@{@"action": @"ACTION_SET_PLAYLIST_NAME", @"playlistName": title ?: @""}] completion:completion];
}

- (void)deletePlaylist:(ILPlaylist *)playlist completion:(void (^)(NSError *error))completion {
    if (!self.isLoggedIn) {
        if (completion) completion([NSError errorWithDomain:@"iList" code:401 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Войдите в аккаунт")}]);
        return;
    }
    NSString *pid = playlist.playlistId;
    if ([pid hasPrefix:@"VL"]) pid = [pid substringFromIndex:2];
    NSDictionary *body = @{@"context": [self webContextAuth:YES], @"playlistId": pid};
    [self postMusicEndpoint:@"playlist/delete" body:body auth:YES completion:^(id json, NSError *err) {
        if (!err) [[NSNotificationCenter defaultCenter] postNotificationName:ILPlaylistsChangedNotification object:nil];
        if (completion) completion(err);
    }];
}

#pragma mark - Audio stream

#pragma mark - Playlists

+ (NSArray<ILPlaylist *> *)cachedPlaylists {
    NSData *data = [[NSUserDefaults standardUserDefaults] objectForKey:@"il_cached_playlists"];
    if (![data isKindOfClass:[NSData class]] || data.length == 0) return @[];
    id arr = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![arr isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *d in arr) if ([d isKindOfClass:[NSDictionary class]]) [out addObject:[ILPlaylist fromDict:d]];
    return out;
}

+ (void)saveCachedPlaylists:(NSArray<ILPlaylist *> *)playlists {
    NSMutableArray *arr = [NSMutableArray array];
    for (ILPlaylist *p in playlists) [arr addObject:[p toDict]];
    NSData *data = [NSJSONSerialization dataWithJSONObject:arr options:0 error:NULL];
    [[NSUserDefaults standardUserDefaults] setObject:data forKey:@"il_cached_playlists"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)fetchUserPlaylistsWithCompletion:(void (^)(NSArray<ILPlaylist *> *playlists, NSError *error))completion {
    if (!self.isLoggedIn) {
        if (completion) completion(nil, [NSError errorWithDomain:@"iList" code:401 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Войдите в аккаунт")}]);
        return;
    }
    [self ensureVisitorWithCompletion:^(NSString *visitor) {
        NSDictionary *body = @{@"context": [self webContextAuth:YES], @"browseId": @"FEmusic_liked_playlists"};
        [self postMusicEndpoint:@"browse" body:body auth:YES completion:^(id json, NSError *err) {
            if (err) { if (completion) completion(nil, err); return; }
            NSMutableArray *list = [NSMutableArray array];
            ILPlaylist *liked = [ILPlaylist new];
            liked.browseId = @"VLLM"; liked.playlistId = @"LM"; liked.title = ILTR(@"Мне нравится");
            liked.author = self.accountName ?: @""; liked.isLiked = YES;
            [list addObject:liked];
            NSMutableSet *seen = [NSMutableSet setWithObject:@"VLLM"];
            for (NSDictionary *it in ILFindAll(json, @"musicTwoRowItemRenderer")) {
                ILPlaylist *p = [self playlistFromTwoRow:it];
                if (p && ![seen containsObject:p.browseId]) { [seen addObject:p.browseId]; [list addObject:p]; }
            }
            [ILInnerTube saveCachedPlaylists:list];
            if (completion) completion(list, nil);
        }];
    }];
}

- (NSArray<ILTrack *> *)tracksFromPlaylistPage:(NSDictionary *)json nextToken:(NSString **)outToken {
    NSMutableArray<ILTrack *> *tracks = [NSMutableArray array];
    NSString *token = nil;
    NSDictionary *shelf = ILFindFirst(json, @"musicPlaylistShelfRenderer");
    NSDictionary *contShelf = json[@"continuationContents"][@"musicPlaylistShelfContinuation"];
    NSArray *contents = nil;
    id tokenHolder = nil;
    if ([shelf isKindOfClass:[NSDictionary class]] && [shelf[@"contents"] isKindOfClass:[NSArray class]]) {
        contents = shelf[@"contents"];
        tokenHolder = shelf;
    } else if ([contShelf isKindOfClass:[NSDictionary class]] && [contShelf[@"contents"] isKindOfClass:[NSArray class]]) {
        contents = contShelf[@"contents"];
        tokenHolder = contShelf;
    } else {
        // Современный ответ на continuation: onResponseReceivedActions → appendContinuationItemsAction.items
        NSMutableArray *actionItems = [NSMutableArray array];
        for (NSString *key in @[@"onResponseReceivedActions", @"onResponseReceivedEndpoints"]) {
            NSArray *actions = json[key];
            if (![actions isKindOfClass:[NSArray class]]) continue;
            for (NSDictionary *act in actions) {
                if (![act isKindOfClass:[NSDictionary class]]) continue;
                NSDictionary *app = act[@"appendContinuationItemsAction"] ?: act[@"reloadContinuationItemsCommand"];
                if (![app isKindOfClass:[NSDictionary class]]) continue;
                NSArray *items = app[@"items"] ?: app[@"continuationItems"];
                if ([items isKindOfClass:[NSArray class]]) [actionItems addObjectsFromArray:items];
            }
        }
        if (actionItems.count) contents = actionItems;
    }
    if (contents) {
        for (id c in contents) {
            if (![c isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary *item = c[@"musicResponsiveListItemRenderer"];
            if ([item isKindOfClass:[NSDictionary class]]) {
                ILTrack *t = [self trackFromResponsiveItem:item];
                if (t) [tracks addObject:t];
            }
            NSDictionary *ci = c[@"continuationItemRenderer"];
            if ([ci isKindOfClass:[NSDictionary class]]) {
                NSString *t = ILString(ci[@"continuationEndpoint"][@"continuationCommand"][@"token"]);
                if (t.length) token = t;
            }
        }
    } else {
        // Fallback: collect responsive items in document order
        for (NSDictionary *item in ILFindAll(json, @"musicResponsiveListItemRenderer")) {
            ILTrack *t = [self trackFromResponsiveItem:item];
            if (t) [tracks addObject:t];
        }
    }
    if (token.length == 0 && tokenHolder) {
        NSArray *conts = tokenHolder[@"continuations"];
        if ([conts isKindOfClass:[NSArray class]] && conts.count) {
            id c0 = conts[0];
            if ([c0 isKindOfClass:[NSDictionary class]]) {
                token = ILString(c0[@"nextContinuationData"][@"continuation"]) ?: ILString(c0[@"reloadContinuationData"][@"continuation"]);
            }
        }
        if (token.length == 0) {
            NSDictionary *ci = ILFindFirst(tokenHolder, @"continuationItemRenderer");
            if ([ci isKindOfClass:[NSDictionary class]]) token = ILString(ci[@"continuationEndpoint"][@"continuationCommand"][@"token"]);
        }
    }
    if (token.length == 0) {
        NSArray *conts = json[@"continuations"];
        if ([conts isKindOfClass:[NSArray class]] && conts.count) {
            id c0 = conts[0];
            if ([c0 isKindOfClass:[NSDictionary class]]) token = ILString(c0[@"nextContinuationData"][@"continuation"]);
        }
    }
    if (token.length == 0) {
        NSDictionary *sectionList = ILFindFirst(json, @"sectionListRenderer");
        if ([sectionList isKindOfClass:[NSDictionary class]]) {
            NSArray *conts = sectionList[@"continuations"];
            if ([conts isKindOfClass:[NSArray class]] && conts.count) {
                id c0 = conts[0];
                if ([c0 isKindOfClass:[NSDictionary class]]) token = ILString(c0[@"nextContinuationData"][@"continuation"]);
            }
        }
    }
    if (token.length == 0) {
        NSDictionary *cc = ILFindFirst(json, @"continuationCommand");
        if ([cc isKindOfClass:[NSDictionary class]]) token = ILString(cc[@"token"]);
    }
    if (outToken) *outToken = token;
    return tracks;
}

- (void)browsePlaylist:(ILPlaylist *)playlist completion:(void (^)(ILPlaylist *full, NSArray<ILTrack *> *tracks, NSError *error))completion {
    if (!playlist.browseId.length) {
        if (completion) completion(nil, nil, [NSError errorWithDomain:@"iList" code:20 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Неверный плейлист")}]);
        return;
    }
    BOOL auth = self.isLoggedIn;
    [self ensureVisitorWithCompletion:^(NSString *visitor) {
        NSDictionary *body = @{@"context": [self webContextAuth:auth], @"browseId": playlist.browseId};
        [self postMusicEndpoint:@"browse" body:body auth:auth completion:^(id json, NSError *err) {
            if (err) { if (completion) completion(nil, nil, err); return; }
            ILPlaylist *full = [ILPlaylist new];
            full.browseId = playlist.browseId;
            full.playlistId = playlist.playlistId;
            full.isLiked = playlist.isLiked;
            full.title = playlist.title;
            full.author = playlist.author;
            full.coverURLString = playlist.coverURLString;
            NSDictionary *mf = json[@"microformat"][@"microformatDataRenderer"];
            if ([mf isKindOfClass:[NSDictionary class]]) {
                NSString *mt = ILString(mf[@"title"]);
                if (mt.length && !playlist.isLiked) full.title = mt;
                NSString *desc = ILString(mf[@"description"]);
                if (desc.length) {
                    NSArray *parts = [desc componentsSeparatedByString:@"•"];
                    if (parts.count >= 2) {
                        NSString *a = [[parts lastObject] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                        if (a.length && !playlist.isLiked) full.author = a;
                    }
                }
                NSArray *thumbs = mf[@"thumbnail"][@"thumbnails"];
                if ([thumbs isKindOfClass:[NSArray class]] && thumbs.count) {
                    id last = thumbs.lastObject;
                    if ([last isKindOfClass:[NSDictionary class]]) {
                        NSString *u = ILString(last[@"url"]);
                        if (u.length) full.coverURLString = u;
                    }
                }
            }
            if (playlist.isLiked) { full.title = ILTR(@"Мне нравится"); full.author = self.accountName ?: @""; }
            NSString *token = nil;
            NSMutableArray<ILTrack *> *all = [NSMutableArray arrayWithArray:[self tracksFromPlaylistPage:json nextToken:&token]];
            ILLog(@"playlist: %@ first page tracks=%lu next=%d", playlist.browseId, (unsigned long)all.count, token.length > 0);
            ILPlaylistLoadTask *task = [ILPlaylistLoadTask new];
            task.tube = self;
            task.full = full;
            task.auth = auth;
            task.all = all;
            task.completion = completion;
            [task loadToken:token];
        }];
    }];
}

#pragma mark - Audio stream

- (NSArray<NSDictionary *> *)playerClients {
    return @[
        @{@"name": @"VISIONOS", @"version": @"1.02", @"ua": kVisionUA, @"client": @{@"osName": @"visionOS", @"osVersion": @"26.5.23O471", @"deviceMake": @"Apple", @"deviceModel": @"RealityDevice17,1"}},
        @{@"name": @"VISIONOS", @"version": @"0.1", @"ua": kVisionOldUA, @"client": @{@"osName": @"VISION_OS", @"osVersion": @"1.3", @"deviceMake": @"Apple", @"deviceModel": @"RealityDevice14,1", @"platform": @"MOBILE"}},
    ];
}

- (BOOL)cachedStreamURL:(NSURL **)outURL userAgent:(NSString **)outUA forVideo:(NSString *)videoId {
    NSDictionary *c = _streamCache[videoId];
    if (!c) return NO;
    if ([c[@"expiry"] doubleValue] < [[NSDate date] timeIntervalSince1970]) { [_streamCache removeObjectForKey:videoId]; return NO; }
    if (outURL) *outURL = [NSURL URLWithString:c[@"url"]];
    if (outUA) *outUA = c[@"ua"];
    return YES;
}

- (void)invalidateCachedStreamForVideo:(NSString *)videoId {
    @synchronized (_streamCache) {
        [_streamCache removeObjectForKey:videoId ?: @""];
    }
}

- (NSURLSessionDataTask *)playerRequestFor:(NSString *)videoId client:(NSDictionary *)c visitor:(NSString *)visitor
                                completion:(void (^)(NSDictionary *result, NSError *error))completion {
    NSMutableDictionary *client = [NSMutableDictionary dictionaryWithDictionary:@{
        @"clientName": c[@"name"], @"clientVersion": c[@"version"], @"gl": @"US", @"hl": @"en", @"visitorData": visitor ?: @""
    }];
    [client addEntriesFromDictionary:c[@"client"]];
    NSDictionary *body = @{
        @"context": @{@"client": client},
        @"videoId": videoId,
        @"playbackContext": @{@"contentPlaybackContext": @{}},
        @"contentCheckOk": @YES,
        @"racyCheckOk": @YES,
    };
    NSDictionary *headers = @{
        @"Content-Type": @"application/json",
        @"X-Goog-Api-Format-Version": @"1",
        @"X-YouTube-Client-Name": @"101",
        @"X-YouTube-Client-Version": c[@"version"],
        @"Origin": @"https://www.youtube.com",
        @"X-Origin": @"https://www.youtube.com",
        @"Referer": @"https://www.youtube.com/",
        @"User-Agent": c[@"ua"],
        @"X-Goog-Visitor-Id": visitor ?: @"",
        @"Accept-Language": @"en-US,en;q=0.9",
    };
    return [self postURL:@"https://www.youtube.com/youtubei/v1/player?prettyPrint=false" headers:headers body:body completion:^(id json, NSInteger status, NSError *err) {
        if (err) { if (completion) completion(nil, err); return; }
        NSDictionary *ps = json[@"playabilityStatus"];
        NSString *st = ILString(ps[@"status"]) ?: @"ERROR";
        NSString *reason = ILString(ps[@"reason"]) ?: @"";
        NSDictionary *result = @{@"status": st, @"reason": reason, @"json": json};
        if (completion) completion(result, nil);
    }];
}

- (void)storeStreamURL:(NSString *)url userAgent:(NSString *)ua expiresIn:(double)expires forVideo:(NSString *)videoId {
    double ex = expires > 0 ? expires : 21600.0;
    double expiry = [[NSDate date] timeIntervalSince1970] + ex - 120.0;
    @synchronized (_streamCache) {
        _streamCache[videoId ?: @""] = @{@"url": url ?: @"", @"ua": ua ?: @"", @"expiry": @(expiry)};
    }
}

- (void)resolveAudioForVideo:(NSString *)videoId completion:(void (^)(NSURL *url, NSString *userAgent, NSError *error))completion {
    if (videoId.length != 11) {
        if (completion) completion(nil, nil, [NSError errorWithDomain:@"iList" code:30 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Неверный идентификатор трека")}]);
        return;
    }
    NSURL *cached = nil; NSString *cachedUA = nil;
    if ([self cachedStreamURL:&cached userAgent:&cachedUA forVideo:videoId]) {
        if (completion) completion(cached, cachedUA, nil);
        return;
    }
    ILResolveTask *task = [ILResolveTask new];
    task.tube = self;
    task.videoId = videoId;
    task.completion = completion;
    if (self.playerVisitor.length > 20) {
        [task runWithVisitor:self.playerVisitor index:0];
    } else {
        [self fetchAnonymousVisitorWithCompletion:^(NSString *v) {
            if (v.length > 20) {
                self.playerVisitor = v;
                [task runWithVisitor:v index:0];
            } else if (completion) {
                completion(nil, nil, [NSError errorWithDomain:@"iList" code:32 userInfo:@{NSLocalizedDescriptionKey: ILTR(@"Нет доступа к YouTube (visitorData)")}]);
            }
        }];
    }
}

@end
