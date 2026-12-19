#import <UIKit/UIKit.h>

/// The small icons of the library screen, drawn in code (template images: tint them).
@interface RDLibraryIcons : NSObject
+ (UIImage *)search;
+ (UIImage *)grid;
+ (UIImage *)list;
+ (UIImage *)filter;
/// Coloured, not templates: a yellow sun and a grey-blue crescent moon (28 pt).
+ (UIImage *)sun;
+ (UIImage *)moon;
+ (UIImage *)check;
// The reader's tools (template images, 24 pt), and the bookmark filled in red (not a template).
+ (UIImage *)back;
+ (UIImage *)textSettings;
+ (UIImage *)contents;
+ (UIImage *)highlighter;
+ (UIImage *)bookmark;
+ (UIImage *)bookmarkFilled;
+ (UIImage *)notes;
+ (UIImage *)goToPage;
+ (UIImage *)pages;
// The three page turns: a page with a curled corner, two squares side by side, two squares stacked.
+ (UIImage *)curlTurn;
+ (UIImage *)slideTurn;
+ (UIImage *)scrollTurn;
/// The four corners of a rounded rectangle, as a stretchable template picture: laid over a square
/// picture and tinted the colour behind it, it rounds the picture's corners without redrawing it.
+ (UIImage *)cornerMaskWithRadius:(CGFloat)radius;
+ (UIImage *)clear;
@end
