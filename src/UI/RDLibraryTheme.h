#import <UIKit/UIKit.h>

/// The library screen's colours: Sunrise (light) or Midnight (dark). The reader has its own themes.
@interface RDLibraryTheme : NSObject
@property (nonatomic, readonly) BOOL dark;
@property (nonatomic, readonly) UIColor *background;
@property (nonatomic, readonly) UIColor *card; // featured card, search field
@property (nonatomic, readonly) UIColor *text;
@property (nonatomic, readonly) UIColor *secondary;
@property (nonatomic, readonly) UIColor *border; // dividers, empty progress bars
@property (nonatomic, readonly) UIColor *accent; // ring, bars, the main button's fill
@property (nonatomic, readonly) UIColor *activeFill;
@property (nonatomic, readonly) UIColor *activeIcon;
@property (nonatomic, readonly) UIColor *onAccent;

/// The theme the reader chose last (light the first time); `+setDark:` keeps the choice.
+ (RDLibraryTheme *)current;
+ (void)setDark:(BOOL)dark;
+ (UIColor *)colorFromHex:(unsigned)hex;
@end
