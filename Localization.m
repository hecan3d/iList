#import "Localization.h"

NSString *const ILLanguageChangedNotification = @"ILLanguageChangedNotification";

static NSDictionary<NSString *, NSString *> *ILEnglishMap(void) {
    static NSDictionary *map;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *path = [[NSBundle mainBundle] pathForResource:@"en_strings" ofType:@"plist"];
        NSDictionary *d = path ? [NSDictionary dictionaryWithContentsOfFile:path] : nil;
        map = [d isKindOfClass:[NSDictionary class]] ? d : @{};
    });
    return map;
}

ILLanguage ILLanguageCurrentSetting(void) {
    NSInteger v = [[NSUserDefaults standardUserDefaults] integerForKey:@"il_language"];
    if (v < 0 || v > 2) v = 0;
    return (ILLanguage)v;
}

BOOL ILLanguageIsEnglish(void) {
    ILLanguage s = ILLanguageCurrentSetting();
    if (s == ILLanguageRussian) return NO;
    if (s == ILLanguageEnglish) return YES;
    NSString *lang = [[NSLocale preferredLanguages] firstObject] ?: @"en";
    return ![lang.lowercaseString hasPrefix:@"ru"];
}

void ILSetLanguageSetting(ILLanguage lang) {
    BOOL before = ILLanguageIsEnglish();
    [[NSUserDefaults standardUserDefaults] setInteger:(NSInteger)lang forKey:@"il_language"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    BOOL after = ILLanguageIsEnglish();
    if (before != after) {
        [[NSNotificationCenter defaultCenter] postNotificationName:ILLanguageChangedNotification object:nil];
    }
}

NSString *ILTR(NSString *ru) {
    if (!ru) return @"";
    if (!ILLanguageIsEnglish()) return ru;
    NSString *en = ILEnglishMap()[ru];
    return en.length ? en : ru;
}

NSString *ILSystemLanguageDisplay(void) {
    NSString *lang = [[NSLocale preferredLanguages] firstObject] ?: @"en";
    return [lang.lowercaseString hasPrefix:@"ru"] ? @"Русский" : @"English";
}

NSString *ILCurrentLanguageDisplay(void) {
    ILLanguage s = ILLanguageCurrentSetting();
    if (s == ILLanguageRussian) return @"Русский";
    if (s == ILLanguageEnglish) return @"English";
    return [NSString stringWithFormat:@"%@ (%@)", ILTR(@"Системный"), ILSystemLanguageDisplay()];
}

NSString *ILPluralSongs(NSInteger n) {
    if (ILLanguageIsEnglish()) return n == 1 ? @"song" : @"songs";
    NSInteger m10 = n % 10, m100 = n % 100;
    if (m10 == 1 && m100 != 11) return @"песня";
    if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return @"песни";
    return @"песен";
}

NSString *ILPluralTracks(NSInteger n) {
    if (ILLanguageIsEnglish()) return n == 1 ? @"track" : @"tracks";
    NSInteger m10 = n % 10, m100 = n % 100;
    if (m10 == 1 && m100 != 11) return @"трек";
    if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return @"трека";
    return @"треков";
}
