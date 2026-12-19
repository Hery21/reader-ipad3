#import <Foundation/Foundation.h>

/// Colours as 0xRRGGBB numbers, for what is drawn by code that does not know UIColor (the PDF
/// drawing) and for working out related colours.
@interface RDColor : NSObject
/// Reads "#rrggbb" (any case). NO, with `rgb` untouched, for anything else.
+ (BOOL)parseHex:(NSString *)hex rgb:(unsigned *)rgb;
/// Each channel scaled by (1 - fraction), rounded; `fraction` is kept within 0...1.
+ (unsigned)darken:(unsigned)rgb by:(double)fraction;
@end
