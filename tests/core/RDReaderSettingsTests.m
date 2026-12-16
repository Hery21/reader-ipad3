#import "RDReaderSettings.h"
#import "RDTest.h"

static BOOL Contains(NSString *text, NSString *part) {
    return [text rangeOfString:part].location != NSNotFound;
}

RDTest(settingsStartWithSensibleDefaults) {
    RDReaderSettings *settings = [RDReaderSettings defaultSettings];
    RDAssertEqualInt(1, settings.themeIndex); // sepia
    RDAssertEqualInt(0, settings.fontIndex);  // the book's own font
    RDAssertTrue(settings.fontSize == 20);
    RDAssertTrue(settings.lineSpacing == 1.5);
    RDAssertTrue(settings.margin == 48);
    RDAssertTrue(settings.paged);
    RDAssertTrue(settings.brightness < 0); // leave the system brightness alone
}

RDTest(thereAreSixThemesWithValidColours) {
    RDAssertEqualInt(6, [RDReaderSettings themes].count);
    NSArray *expectedNames = @[ @"White", @"Sepia", @"Gray", @"Dark", @"Black", @"Night" ];
    NSMutableArray *names = [NSMutableArray array];
    for (RDReaderTheme *theme in [RDReaderSettings themes]) {
        [names addObject:theme.name];
        for (NSString *color in @[ theme.background, theme.text, theme.link ]) {
            RDAssertEqualInt(7, color.length); // #rrggbb
            RDAssertTrue([color hasPrefix:@"#"]);
            NSScanner *scanner = [NSScanner scannerWithString:[color substringFromIndex:1]];
            unsigned value;
            RDAssertTrue([scanner scanHexInt:&value] && scanner.isAtEnd);
        }
        RDAssertTrue(![theme.background isEqualToString:theme.text]);
    }
    RDAssertEqualObjects(expectedNames, names);
}

RDTest(thereAreFontChoicesAndTheFirstIsTheBooksOwn) {
    NSArray *fonts = [RDReaderSettings fonts];
    RDAssertTrue(fonts.count >= 5);
    RDAssertEqualObjects(@"Original", [[fonts objectAtIndex:0] name]);
    RDAssertTrue([[fonts objectAtIndex:0] cssFamily] == nil);
    for (NSUInteger i = 1; i < fonts.count; i++)
        RDAssertTrue([[[fonts objectAtIndex:i] cssFamily] length] > 0);
}

RDTest(cssCarriesTheThemeSizeAndSpacing) {
    RDReaderSettings *settings = [RDReaderSettings defaultSettings];
    [settings setThemeIndex:3
                  fontIndex:1
                   fontSize:26
                lineSpacing:1.7
                     margin:64
                      paged:NO
                 brightness:0.4];
    RDReaderTheme *dark = [[RDReaderSettings themes] objectAtIndex:3];
    NSString *css = [settings css];
    RDAssertTrue(Contains(css, dark.background));
    RDAssertTrue(Contains(css, dark.text));
    RDAssertTrue(Contains(css, dark.link));
    RDAssertTrue(Contains(css, @"font-size: 26px"));
    RDAssertTrue(Contains(css, @"line-height: 1.7"));
    RDAssertTrue(Contains(css, [[[RDReaderSettings fonts] objectAtIndex:1] cssFamily]));
}

RDTest(cssColoursTheBodyAndEverythingInsideIt) {
    RDReaderSettings *settings = [RDReaderSettings defaultSettings];
    NSString *textColor = [NSString stringWithFormat:@"color: %@ !important", settings.theme.text];
    NSString *bodyRule = nil, *everythingRule = nil;
    for (NSString *line in [[settings css] componentsSeparatedByString:@"\n"]) {
        if ([line hasPrefix:@"body {"])
            bodyRule = line;
        if ([line hasPrefix:@"body * {"])
            everythingRule = line;
    }
    RDAssertTrue(Contains(bodyRule, textColor));
    RDAssertTrue(Contains(everythingRule, textColor));
}

RDTest(theOriginalFontLeavesTheBooksFontAlone) {
    RDReaderSettings *settings = [RDReaderSettings defaultSettings];
    RDAssertTrue(!Contains([settings css], @"font-family"));
    [settings setThemeIndex:1
                  fontIndex:2
                   fontSize:20
                lineSpacing:1.5
                     margin:48
                      paged:YES
                 brightness:-1];
    RDAssertTrue(Contains([settings css], @"font-family"));
}

RDTest(cssKeepsImagesInsideThePage) {
    NSString *css = [[RDReaderSettings defaultSettings] css];
    RDAssertTrue(Contains(css, @"max-width"));
}

RDTest(outOfRangeValuesAreClamped) {
    RDReaderSettings *settings = [RDReaderSettings defaultSettings];
    [settings setThemeIndex:99
                  fontIndex:99
                   fontSize:3
                lineSpacing:9
                     margin:-5
                      paged:YES
                 brightness:7];
    RDAssertEqualInt(5, settings.themeIndex);
    RDAssertEqualInt([RDReaderSettings fonts].count - 1, settings.fontIndex);
    RDAssertTrue(settings.fontSize == 12);
    RDAssertTrue(settings.lineSpacing == 2.0);
    RDAssertTrue(settings.margin == 0);
    RDAssertTrue(settings.brightness == 1);
    [settings setThemeIndex:0
                  fontIndex:0
                   fontSize:500
                lineSpacing:0
                     margin:9999
                      paged:NO
                 brightness:-4];
    RDAssertTrue(settings.fontSize == 44);
    RDAssertTrue(settings.lineSpacing == 1.2);
    RDAssertTrue(settings.margin == 120);
    RDAssertTrue(settings.brightness < 0);
}

RDTest(nonsenseNumbersFallBackToTheDefaults) {
    RDReaderSettings *settings = [RDReaderSettings defaultSettings];
    [settings setThemeIndex:0
                  fontIndex:0
                   fontSize:NAN
                lineSpacing:NAN
                     margin:NAN
                      paged:YES
                 brightness:NAN];
    RDAssertTrue(settings.fontSize == 20);
    RDAssertTrue(settings.lineSpacing == 1.5);
    RDAssertTrue(settings.margin == 48);
    RDAssertTrue(settings.brightness < 0);
}

RDTest(settingsRoundTripThroughADictionary) {
    RDReaderSettings *settings = [RDReaderSettings defaultSettings];
    [settings setThemeIndex:4
                  fontIndex:3
                   fontSize:30
                lineSpacing:1.8
                     margin:72
                      paged:NO
                 brightness:0.25];
    RDReaderSettings *restored =
        [RDReaderSettings settingsFromDictionary:[settings dictionaryRepresentation]];
    RDAssertEqualInt(4, restored.themeIndex);
    RDAssertEqualInt(3, restored.fontIndex);
    RDAssertTrue(restored.fontSize == 30 && restored.lineSpacing == 1.8 && restored.margin == 72);
    RDAssertTrue(!restored.paged);
    RDAssertTrue(restored.brightness == 0.25);
}

RDTest(aDamagedDictionaryGivesDefaultsForWhatIsWrong) {
    RDReaderSettings *defaults = [RDReaderSettings defaultSettings];
    RDAssertEqualInt(defaults.themeIndex, [RDReaderSettings settingsFromDictionary:nil].themeIndex);
    RDAssertEqualInt(defaults.themeIndex,
                     [RDReaderSettings settingsFromDictionary:(NSDictionary *)@"junk"].themeIndex);
    NSDictionary *mixed = @{
        @"theme" : @"not a number",
        @"fontSize" : [NSNumber numberWithInt:28],
        @"paged" : @"yes",
        @"margin" : [NSNumber numberWithInt:-9]
    };
    RDReaderSettings *restored = [RDReaderSettings settingsFromDictionary:mixed];
    RDAssertEqualInt(defaults.themeIndex, restored.themeIndex); // wrong type: default
    RDAssertTrue(restored.fontSize == 28);                      // good value kept
    RDAssertTrue(restored.paged == defaults.paged);
    RDAssertTrue(restored.margin == 0); // out of range: clamped, not discarded
}
