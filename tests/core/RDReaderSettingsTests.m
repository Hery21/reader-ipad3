#import "RDReaderSettings.h"
#import "RDTest.h"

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

// ---- the layout fingerprint ----

RDTest(theLayoutKeyChangesWithAnythingThatMovesTheText) {
    RDReaderSettings *base = [RDReaderSettings defaultSettings];
    NSString *key = [base layoutKey];
    RDAssertTrue(key.length > 0);
    RDAssertEqualObjects(key, [[RDReaderSettings defaultSettings] layoutKey]);
    // Each of these changes the picture of every page, so each must change the key.
    // theme, font, size, spacing, margin, paged
    static const double changes[][6] = {
        {2, 0, 20, 1.5, 48, 1}, {1, 3, 20, 1.5, 48, 1}, {1, 0, 22, 1.5, 48, 1},
        {1, 0, 20, 1.7, 48, 1}, {1, 0, 20, 1.5, 64, 1}, {1, 0, 20, 1.5, 48, 0},
    };
    for (int i = 0; i < 6; i++) {
        RDReaderSettings *other = [RDReaderSettings defaultSettings];
        [other setThemeIndex:(NSUInteger)changes[i][0]
                   fontIndex:(NSUInteger)changes[i][1]
                    fontSize:changes[i][2]
                 lineSpacing:changes[i][3]
                      margin:changes[i][4]
                       paged:changes[i][5] != 0
                  brightness:-1];
        RDAssertTrue(![[other layoutKey] isEqualToString:key]);
    }
}

RDTest(theLayoutKeyIgnoresBrightness) {
    RDReaderSettings *a = [RDReaderSettings defaultSettings],
                     *b = [RDReaderSettings defaultSettings];
    [b setThemeIndex:a.themeIndex
           fontIndex:a.fontIndex
            fontSize:a.fontSize
         lineSpacing:a.lineSpacing
              margin:a.margin
               paged:a.paged
          brightness:0.3];
    RDAssertEqualObjects([a layoutKey], [b layoutKey]);
}

RDTest(theLayoutKeyIsSafeInAFileName) {
    NSCharacterSet *allowed = [NSCharacterSet
        characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789-_."];
    for (NSString *character in
         [[[RDReaderSettings defaultSettings] layoutKey] componentsSeparatedByString:@""]) {
        if (character.length)
            RDAssertTrue([character rangeOfCharacterFromSet:allowed].location != NSNotFound);
    }
}

RDTest(textSizeStepsUpAndDownALadderAndStopsAtTheEnds) {
    RDAssertTrue([RDReaderSettings fontSizeAfter:20 step:1] == 22);
    RDAssertTrue([RDReaderSettings fontSizeAfter:20 step:-1] == 18);
    RDAssertTrue([RDReaderSettings fontSizeAfter:44 step:1] == 44);
    RDAssertTrue([RDReaderSettings fontSizeAfter:12 step:-1] == 12);
    // A size between rungs (from an older version, or clamping) goes to the next rung that way.
    RDAssertTrue([RDReaderSettings fontSizeAfter:21 step:1] == 22);
    RDAssertTrue([RDReaderSettings fontSizeAfter:21 step:-1] == 20);
    // Every rung is a size the settings accept unchanged.
    double size = 12;
    for (int i = 0; i < 20; i++) {
        double next = [RDReaderSettings fontSizeAfter:size step:1];
        RDAssertTrue(next >= size && next <= 44);
        size = next;
    }
    RDAssertTrue(size == 44);
}

// ---- page turn ----

RDTest(pageTurnStartsAsCurlIsSavedAndKeptInRange) {
    RDReaderSettings *settings = [RDReaderSettings defaultSettings];
    RDAssertEqualInt(RDPageTurnCurl, settings.pageTurn);
    settings.pageTurn = RDPageTurnScroll;
    RDReaderSettings *restored =
        [RDReaderSettings settingsFromDictionary:[settings dictionaryRepresentation]];
    RDAssertEqualInt(RDPageTurnScroll, restored.pageTurn);
    settings.pageTurn = 9;
    RDAssertEqualInt(RDPageTurnCurl, settings.pageTurn);
    NSDictionary *bad = [NSDictionary dictionaryWithObject:[NSNumber numberWithInt:7]
                                                    forKey:@"pageTurn"];
    RDAssertEqualInt(RDPageTurnCurl, [RDReaderSettings settingsFromDictionary:bad].pageTurn);
    // Turning style does not move the text, so laid-out pages stay good.
    RDReaderSettings *slid = [RDReaderSettings defaultSettings];
    slid.pageTurn = RDPageTurnSlideHorizontal;
    RDAssertEqualObjects([[RDReaderSettings defaultSettings] layoutKey], [slid layoutKey]);
}

// ---- trimming margins (PDF) ----

RDTest(trimmingMarginsIsOnByDefaultAndSaved) {
    RDReaderSettings *settings = [RDReaderSettings defaultSettings];
    RDAssertTrue(settings.trimMargins);
    settings.trimMargins = NO;
    RDReaderSettings *restored =
        [RDReaderSettings settingsFromDictionary:[settings dictionaryRepresentation]];
    RDAssertTrue(!restored.trimMargins);
    NSDictionary *bad = [NSDictionary dictionaryWithObject:@"no" forKey:@"trimMargins"];
    RDAssertTrue([RDReaderSettings settingsFromDictionary:bad].trimMargins);
    // It changes how PDF pages are cut, not how EPUB text lies on a page.
    RDAssertEqualObjects([[RDReaderSettings defaultSettings] layoutKey], [settings layoutKey]);
}
