#import <Foundation/Foundation.h>

/// Picks, after the pages have changed (the screen turned, the font changed), the new page that
/// shows the most of what was on the old one.
@interface RDPageOverlap : NSObject
/// `pageStarts` are the first character of each page, ascending, the first being 0; page i runs to
/// the next start (the last to `total`). Returns the page sharing the most characters with `range`
/// (the earlier on a tie). An empty range, or one past the end, gives the page holding its start
/// (the last page past the end).
+ (NSUInteger)pageForRange:(NSRange)range pageStarts:(NSArray *)pageStarts total:(NSUInteger)total;
@end
