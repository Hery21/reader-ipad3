#import "RDReaderSettings.h"
#import "RDColor.h"
#import "RDJSONValues.h"

static const double kMinFontSize = 12, kMaxFontSize = 44, kDefaultFontSize = 20;
static const double kMinLineSpacing = 1.2, kMaxLineSpacing = 2.0, kDefaultLineSpacing = 1.5;
static const double kMinMargin = 0, kMaxMargin = 120, kDefaultMargin = 48;

static double Clamped(double value, double low, double high, double fallback) {
    if (value != value)
        return fallback; // NaN
    return value < low ? low : (value > high ? high : value);
}

@implementation RDReaderTheme

@synthesize name = _name;
@synthesize background = _background;
@synthesize text = _text;
@synthesize link = _link;
@synthesize inkRGB = _inkRGB;
@synthesize paperRGB = _paperRGB;

- (instancetype)initWithName:(NSString *)name
                  background:(NSString *)background
                        text:(NSString *)text
                        link:(NSString *)link {
    if ((self = [super init])) {
        _name = [name copy];
        _background = [background copy];
        _text = [text copy];
        _link = [link copy];
        _inkRGB = 0x000000;
        _paperRGB = 0xFFFFFF;
        [RDColor parseHex:text rgb:&_inkRGB];
        [RDColor parseHex:background rgb:&_paperRGB];
    }
    return self;
}

- (unsigned)backdropRGB {
    return [RDColor darken:_paperRGB by:0.08];
}

@end

@implementation RDReaderFont

@synthesize name = _name;
@synthesize cssFamily = _cssFamily;

- (instancetype)initWithName:(NSString *)name cssFamily:(NSString *)cssFamily {
    if ((self = [super init])) {
        _name = [name copy];
        _cssFamily = [cssFamily copy];
    }
    return self;
}

@end

@implementation RDReaderSettings

@synthesize themeIndex = _themeIndex;
@synthesize fontIndex = _fontIndex;
@synthesize fontSize = _fontSize;
@synthesize lineSpacing = _lineSpacing;
@synthesize margin = _margin;
@synthesize paged = _paged;
@synthesize brightness = _brightness;
@synthesize pageTurn = _pageTurn;
@synthesize trimMargins = _trimMargins;

+ (NSArray *)themes {
    static NSArray *themes = nil;
    if (!themes) {
        themes = [[NSArray alloc] initWithObjects:[[RDReaderTheme alloc] initWithName:@"White"
                                                                           background:@"#ffffff"
                                                                                 text:@"#1a1a1a"
                                                                                 link:@"#1c5fb5"],
                                                  [[RDReaderTheme alloc] initWithName:@"Sepia"
                                                                           background:@"#f4ecd8"
                                                                                 text:@"#5b4636"
                                                                                 link:@"#8a4b1f"],
                                                  [[RDReaderTheme alloc] initWithName:@"Gray"
                                                                           background:@"#cfcfd2"
                                                                                 text:@"#222226"
                                                                                 link:@"#244f8f"],
                                                  [[RDReaderTheme alloc] initWithName:@"Dark"
                                                                           background:@"#2b2b2e"
                                                                                 text:@"#d0d0d0"
                                                                                 link:@"#8ab4f8"],
                                                  [[RDReaderTheme alloc] initWithName:@"Black"
                                                                           background:@"#000000"
                                                                                 text:@"#b0b0b0"
                                                                                 link:@"#7aa7e8"],
                                                  [[RDReaderTheme alloc] initWithName:@"Night"
                                                                           background:@"#101018"
                                                                                 text:@"#9aa5b8"
                                                                                 link:@"#6f8fc9"],
                                                  nil];
    }
    return themes;
}

+ (NSArray *)fonts {
    static NSArray *fonts = nil;
    if (!fonts) {
        fonts = [[NSArray alloc]
            initWithObjects:[[RDReaderFont alloc] initWithName:@"Original" cssFamily:nil],
                            [[RDReaderFont alloc] initWithName:@"Georgia"
                                                     cssFamily:@"Georgia, serif"],
                            [[RDReaderFont alloc]
                                initWithName:@"Palatino"
                                   cssFamily:@"Palatino, \"Palatino Linotype\", serif"],
                            [[RDReaderFont alloc]
                                initWithName:@"Times New Roman"
                                   cssFamily:@"\"Times New Roman\", Times, serif"],
                            [[RDReaderFont alloc] initWithName:@"Baskerville"
                                                     cssFamily:@"Baskerville, Georgia, serif"],
                            [[RDReaderFont alloc]
                                initWithName:@"Helvetica Neue"
                                   cssFamily:@"\"Helvetica Neue\", Helvetica, sans-serif"],
                            [[RDReaderFont alloc]
                                initWithName:@"Avenir Next"
                                   cssFamily:@"\"Avenir Next\", Avenir, sans-serif"],
                            [[RDReaderFont alloc] initWithName:@"Verdana"
                                                     cssFamily:@"Verdana, sans-serif"],
                            nil];
    }
    return fonts;
}

+ (double)fontSizeAfter:(double)size step:(NSInteger)step {
    static const double ladder[] = {12, 14, 16, 18, 20, 22, 24, 27, 30, 34, 38, 44};
    const int count = sizeof ladder / sizeof ladder[0];
    if (step > 0) {
        for (int i = 0; i < count; i++)
            if (ladder[i] > size)
                return ladder[i];
        return ladder[count - 1];
    }
    if (step < 0) {
        for (int i = count - 1; i >= 0; i--)
            if (ladder[i] < size)
                return ladder[i];
        return ladder[0];
    }
    return size;
}

+ (RDReaderSettings *)defaultSettings {
    RDReaderSettings *settings = [[RDReaderSettings alloc] init];
    [settings setThemeIndex:1
                  fontIndex:0
                   fontSize:kDefaultFontSize
                lineSpacing:kDefaultLineSpacing
                     margin:kDefaultMargin
                      paged:YES
                 brightness:-1];
    settings.trimMargins = YES;
    return settings;
}

- (void)setThemeIndex:(NSUInteger)themeIndex
            fontIndex:(NSUInteger)fontIndex
             fontSize:(double)fontSize
          lineSpacing:(double)lineSpacing
               margin:(double)margin
                paged:(BOOL)paged
           brightness:(double)brightness {
    _themeIndex = MIN(themeIndex, [RDReaderSettings themes].count - 1);
    _fontIndex = MIN(fontIndex, [RDReaderSettings fonts].count - 1);
    _fontSize = Clamped(fontSize, kMinFontSize, kMaxFontSize, kDefaultFontSize);
    _lineSpacing = Clamped(lineSpacing, kMinLineSpacing, kMaxLineSpacing, kDefaultLineSpacing);
    _margin = Clamped(margin, kMinMargin, kMaxMargin, kDefaultMargin);
    _paged = paged;
    _brightness =
        brightness != brightness || brightness < 0 ? -1 : (brightness > 1 ? 1 : brightness);
}

- (void)setPageTurn:(RDPageTurn)pageTurn {
    _pageTurn = pageTurn < RDPageTurnCount ? pageTurn : RDPageTurnCurl;
}

+ (RDReaderSettings *)settingsFromDictionary:(NSDictionary *)dictionary {
    RDReaderSettings *settings = [self defaultSettings];
    if (![dictionary isKindOfClass:[NSDictionary class]])
        return settings;
    NSUInteger theme = settings.themeIndex, font = settings.fontIndex;
    RDJSONReadCount(dictionary, @"theme", &theme);
    RDJSONReadCount(dictionary, @"font", &font);
    double size = settings.fontSize, spacing = settings.lineSpacing, margin = settings.margin,
           brightness = settings.brightness;
    id number;
    if ([(number = [dictionary objectForKey:@"fontSize"]) isKindOfClass:[NSNumber class]])
        size = [number doubleValue];
    if ([(number = [dictionary objectForKey:@"lineSpacing"]) isKindOfClass:[NSNumber class]])
        spacing = [number doubleValue];
    if ([(number = [dictionary objectForKey:@"margin"]) isKindOfClass:[NSNumber class]])
        margin = [number doubleValue];
    if ([(number = [dictionary objectForKey:@"brightness"]) isKindOfClass:[NSNumber class]])
        brightness = [number doubleValue];
    BOOL paged = settings.paged;
    if ([(number = [dictionary objectForKey:@"paged"]) isKindOfClass:[NSNumber class]])
        paged = [number boolValue];
    [settings setThemeIndex:theme
                  fontIndex:font
                   fontSize:size
                lineSpacing:spacing
                     margin:margin
                      paged:paged
                 brightness:brightness];
    if ([(number = [dictionary objectForKey:@"trimMargins"]) isKindOfClass:[NSNumber class]])
        settings.trimMargins = [number boolValue];
    if ([(number = [dictionary objectForKey:@"pageTurn"]) isKindOfClass:[NSNumber class]])
        settings.pageTurn = [number unsignedIntegerValue];
    return settings;
}

- (NSDictionary *)dictionaryRepresentation {
    return [NSDictionary
        dictionaryWithObjectsAndKeys:[NSNumber numberWithUnsignedInteger:_themeIndex], @"theme",
                                     [NSNumber numberWithUnsignedInteger:_fontIndex], @"font",
                                     [NSNumber numberWithDouble:_fontSize], @"fontSize",
                                     [NSNumber numberWithDouble:_lineSpacing], @"lineSpacing",
                                     [NSNumber numberWithDouble:_margin], @"margin",
                                     [NSNumber numberWithBool:_paged], @"paged",
                                     [NSNumber numberWithDouble:_brightness], @"brightness",
                                     [NSNumber numberWithUnsignedInteger:_pageTurn], @"pageTurn",
                                     [NSNumber numberWithBool:_trimMargins], @"trimMargins", nil];
}

- (RDReaderTheme *)theme {
    return [[RDReaderSettings themes] objectAtIndex:_themeIndex];
}
- (RDReaderFont *)font {
    return [[RDReaderSettings fonts] objectAtIndex:_fontIndex];
}

- (NSString *)layoutKey {
    return [NSString stringWithFormat:@"t%luf%lus%gl%gm%gp%d", (unsigned long)_themeIndex,
                                      (unsigned long)_fontIndex, _fontSize, _lineSpacing, _margin,
                                      _paged ? 1 : 0];
}

@end
