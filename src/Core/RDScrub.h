#import <Foundation/Foundation.h>

/// Where a slider's knob is and which page that is, for dragging through a book.
@interface RDScrub : NSObject
/// The page at `fraction` (0 = the left end, 1 = the right) of a slider for `pageCount` pages: the
/// nearest page, always a real one (a fraction out of range, or NaN, gives the first or last).
+ (NSUInteger)pageAtFraction:(double)fraction pageCount:(NSUInteger)pageCount;
/// Where page `page` sits on the slider, 0...1 (0 for a book of one page; a page past the end is
/// 1).
+ (double)fractionOfPage:(NSUInteger)page pageCount:(NSUInteger)pageCount;
@end
