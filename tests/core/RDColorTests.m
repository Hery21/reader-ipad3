#import "RDColor.h"
#import "RDReaderSettings.h"
#import "RDTest.h"

RDTest(aHexColourIsReadAsRGB) {
    unsigned rgb = 7;
    RDAssertTrue([RDColor parseHex:@"#f4ecd8" rgb:&rgb]);
    RDAssertEqualInt(0xF4ECD8, rgb);
    RDAssertTrue([RDColor parseHex:@"#FF9B2F" rgb:&rgb]);
    RDAssertEqualInt(0xFF9B2F, rgb);
    RDAssertTrue([RDColor parseHex:@"#000000" rgb:&rgb]);
    RDAssertEqualInt(0, rgb);
}

RDTest(aBadHexColourIsRefusedAndLeavesTheValueAlone) {
    unsigned rgb = 7;
    RDAssertTrue(![RDColor parseHex:nil rgb:&rgb]);
    RDAssertTrue(![RDColor parseHex:@"" rgb:&rgb]);
    RDAssertTrue(![RDColor parseHex:@"f4ecd8" rgb:&rgb]);   // no #
    RDAssertTrue(![RDColor parseHex:@"#f4ecd" rgb:&rgb]);   // too short
    RDAssertTrue(![RDColor parseHex:@"#f4ecd8a" rgb:&rgb]); // too long
    RDAssertTrue(![RDColor parseHex:@"xf4ecd8" rgb:&rgb]);  // seven characters, no #
    RDAssertTrue(![RDColor parseHex:@"#gggggg" rgb:&rgb]);
    RDAssertTrue(![RDColor parseHex:@"#f4 cd8" rgb:&rgb]);
    RDAssertEqualInt(7, rgb);
}

RDTest(darkeningScalesEachChannelAndRounds) {
    RDAssertEqualInt(0xE0D9C7, [RDColor darken:0xF4ECD8 by:0.08]);
    RDAssertEqualInt(0x000000, [RDColor darken:0x000000 by:0.5]);
    RDAssertEqualInt(0x808080, [RDColor darken:0xFFFFFF by:0.5]); // 127.5 rounds up
    RDAssertEqualInt(0xF4ECD8, [RDColor darken:0xF4ECD8 by:0]);
    RDAssertEqualInt(0x000000, [RDColor darken:0xF4ECD8 by:1]);
    RDAssertEqualInt(0xF4ECD8, [RDColor darken:0xF4ECD8 by:-3]); // clamped
    RDAssertEqualInt(0x000000, [RDColor darken:0xF4ECD8 by:7]);
}

RDTest(everyThemeHasInkPaperAndAnInsetBackdropForPDFPages) {
    NSArray *themes = [RDReaderSettings themes];
    RDReaderTheme *white = [themes objectAtIndex:0], *sepia = [themes objectAtIndex:1],
                  *black = [themes objectAtIndex:4];
    RDAssertEqualInt(0xFFFFFF, white.paperRGB);
    RDAssertEqualInt(0x1A1A1A, white.inkRGB);
    RDAssertEqualInt(0xF4ECD8, sepia.paperRGB);
    RDAssertEqualInt(0x5B4636, sepia.inkRGB);
    RDAssertEqualInt(0xE0D9C7, sepia.backdropRGB);
    RDAssertEqualInt(0x000000, black.paperRGB);
    RDAssertEqualInt(0x000000, black.backdropRGB); // cannot get darker
    for (RDReaderTheme *theme in themes)
        RDAssertTrue(theme.inkRGB != theme.paperRGB);
}

RDTest(everyThemeHasAnAccentThatIsItsOwnLinkColour) {
    NSArray *themes = [RDReaderSettings themes];
    RDAssertEqualInt(0x1C5FB5, [[themes objectAtIndex:0] accentRGB]); // White: blue
    RDAssertEqualInt(0x8A4B1F, [[themes objectAtIndex:1] accentRGB]); // Sepia: brown
    RDAssertEqualInt(0x6F8FC9, [[themes objectAtIndex:5] accentRGB]); // Night: periwinkle
    for (RDReaderTheme *theme in themes) {
        // It must show on its own paper.
        RDAssertTrue(theme.accentRGB != theme.paperRGB);
        RDAssertTrue(theme.accentRGB != theme.inkRGB);
    }
}
