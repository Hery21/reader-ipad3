#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// One of the colour presets for the page: text and paper together, as "#rrggbb".
@interface RDReaderTheme : NSObject {
  @private
    NSString *_name;
    NSString *_background;
    NSString *_text;
    NSString *_link;
    unsigned _inkRGB;
    unsigned _paperRGB;
    unsigned _accentRGB;
}
- (instancetype)initWithName:(NSString *)name
                  background:(NSString *)background
                        text:(NSString *)text
                        link:(NSString *)link;
@property (nonatomic, readonly) NSString *name;
@property (nonatomic, readonly) NSString *background;
@property (nonatomic, readonly) NSString *text;
@property (nonatomic, readonly) NSString *link;
/// The text and paper colours as 0xRRGGBB, for drawing PDF pages in the theme (black becomes the
/// ink, white the paper).
@property (nonatomic, readonly) unsigned inkRGB;
@property (nonatomic, readonly) unsigned paperRGB;
/// The colour for what is switched on or chosen (a selected pill, a button): the theme's link
/// colour, which was picked to show on its paper. Text on it can be the paper colour.
@property (nonatomic, readonly) unsigned accentRGB;
/// The paper a little darker (8%), for what lies behind PDF pages, so each page reads as a sheet.
@property (nonatomic, readonly) unsigned backdropRGB;
@end

/// A choice of typeface. The first, "Original", leaves the book's own fonts alone.
@interface RDReaderFont : NSObject {
  @private
    NSString *_name;
    NSString *_cssFamily;
}
- (instancetype)initWithName:(NSString *)name cssFamily:(nullable NSString *)cssFamily;
@property (nonatomic, readonly) NSString *name;
/// The CSS `font-family` value, or nil for Original.
@property (nonatomic, readonly, nullable) NSString *cssFamily;
@end

/// How the reader moves through a book: pages that curl like paper or slide sideways, or one
/// continuous scroll from top to bottom.
typedef NS_ENUM(NSUInteger, RDPageTurn) {
    RDPageTurnCurl,
    RDPageTurnSlideHorizontal,
    RDPageTurnScroll,
    RDPageTurnCount
};

/// How the reader looks: theme, font, size, spacing and margins, scroll or paged, and brightness.
/// Every value is kept in range, so a bad saved value can never produce an unreadable page.
@interface RDReaderSettings : NSObject {
  @private
    NSUInteger _themeIndex;
    NSUInteger _fontIndex;
    double _fontSize;
    double _lineSpacing;
    double _margin;
    BOOL _paged;
    double _brightness;
    RDPageTurn _pageTurn;
}

/// Six presets: White, Sepia, Gray, Dark, Black, Night.
+ (NSArray<RDReaderTheme *> *)themes;
+ (NSArray<RDReaderFont *> *)fonts;

/// The text size one rung up (`step` > 0) or down (`step` < 0) a fixed ladder from `size`, for the
/// A+ and A- buttons. Stops at the smallest and largest sizes.
+ (double)fontSizeAfter:(double)size step:(NSInteger)step;

+ (RDReaderSettings *)defaultSettings;
/// Reads what -dictionaryRepresentation wrote. Anything missing or of the wrong type takes its
/// default; numbers out of range are clamped.
+ (RDReaderSettings *)settingsFromDictionary:(nullable NSDictionary *)dictionary;
- (NSDictionary *)dictionaryRepresentation;

@property (nonatomic, readonly) NSUInteger themeIndex;
@property (nonatomic, readonly) NSUInteger fontIndex;
/// Points (CSS px), 12...44.
@property (nonatomic, readonly) double fontSize;
/// A multiple of the font size, 1.2...2.0.
@property (nonatomic, readonly) double lineSpacing;
/// Space left and right of the text in px, 0...120.
@property (nonatomic, readonly) double margin;
/// Horizontal pages (YES) or one long scroll (NO).
@property (nonatomic, readonly) BOOL paged;
/// 0...1, or a negative number to leave the system brightness alone.
@property (nonatomic, readonly) double brightness;

/// Curl by default; a value out of range becomes curl. Not part of the layout key.
@property (nonatomic) RDPageTurn pageTurn;

- (void)setThemeIndex:(NSUInteger)themeIndex
            fontIndex:(NSUInteger)fontIndex
             fontSize:(double)fontSize
          lineSpacing:(double)lineSpacing
               margin:(double)margin
                paged:(BOOL)paged
           brightness:(double)brightness;

- (RDReaderTheme *)theme;
- (RDReaderFont *)font;

/// A short name for everything that changes how the text lies on the page (theme, font, size,
/// spacing, margin, scroll or paged; not brightness), safe in a file name. Pictures of pages are
/// only good for the layout they were taken with, so they are filed under this.
- (NSString *)layoutKey;

@end

NS_ASSUME_NONNULL_END
