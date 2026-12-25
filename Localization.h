#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, ILLanguage) {
    ILLanguageSystem = 0,
    ILLanguageRussian = 1,
    ILLanguageEnglish = 2
};

extern NSString *const ILLanguageChangedNotification;

ILLanguage ILLanguageCurrentSetting(void);
BOOL ILLanguageIsEnglish(void);
void ILSetLanguageSetting(ILLanguage lang);
NSString *ILTR(NSString *ru);
NSString *ILCurrentLanguageDisplay(void);
NSString *ILSystemLanguageDisplay(void);
NSString *ILPluralSongs(NSInteger n);
NSString *ILPluralTracks(NSInteger n);
