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
+ (UIImage *)clear;
@end
