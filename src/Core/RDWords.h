#import <Foundation/Foundation.h>

/// Where words begin and end in a piece of text; shared by the EPUB text and the PDF page text.
@interface RDWords : NSObject
/// The word around `index`: a run of letters and digits, with an apostrophe or hyphen inside it. A
/// character that is not part of a word is a range of its own. Past the end: an empty range at the
/// end.
+ (NSRange)wordRangeInString:(NSString *)string atIndex:(NSUInteger)index;
@end
