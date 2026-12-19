#import "RDLibraryTheme.h"

static NSString *const kThemeKey = @"RDLibraryDark";

@implementation RDLibraryTheme

+ (UIColor *)colorFromHex:(unsigned)hex {
    return [UIColor colorWithRed:((hex >> 16) & 255) / 255.0
                           green:((hex >> 8) & 255) / 255.0
                            blue:(hex & 255) / 255.0
                           alpha:1];
}

- (instancetype)initDark:(BOOL)dark {
    if ((self = [super init])) {
        _dark = dark;
        _background = [RDLibraryTheme colorFromHex:dark ? 0x14173A : 0xFAF4E8];
        _card = [RDLibraryTheme colorFromHex:dark ? 0x1E2250 : 0xF1E9D8];
        _text = [RDLibraryTheme colorFromHex:dark ? 0xF4EDE0 : 0x2E2A24];
        _secondary = [RDLibraryTheme colorFromHex:dark ? 0xA7A8C9 : 0x6B665C];
        _border = [RDLibraryTheme colorFromHex:dark ? 0x2E3370 : 0xE2D8C3];
        _accent = [RDLibraryTheme colorFromHex:dark ? 0xFFB830 : 0xFF9B2F];
        _activeFill = [RDLibraryTheme colorFromHex:dark ? 0x5A4A1E : 0xFF9B2F];
        _activeIcon = dark ? _accent : [RDLibraryTheme colorFromHex:0x2E2A24];
        _onAccent = [RDLibraryTheme colorFromHex:dark ? 0x14173A : 0x2E2A24];
    }
    return self;
}

+ (RDLibraryTheme *)current {
    static RDLibraryTheme *light, *dark;
    if (!light) {
        light = [[RDLibraryTheme alloc] initDark:NO];
        dark = [[RDLibraryTheme alloc] initDark:YES];
    }
    return [[NSUserDefaults standardUserDefaults] boolForKey:kThemeKey] ? dark : light;
}

+ (void)setDark:(BOOL)dark {
    [[NSUserDefaults standardUserDefaults] setBool:dark forKey:kThemeKey];
}

@end
