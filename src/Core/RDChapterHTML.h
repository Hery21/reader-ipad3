#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Facts about a chapter's XHTML read straight from its bytes, without parsing it.
@interface RDChapterHTML : NSObject

/// About how many characters of text the chapter's body holds, counted the way the page counts them
/// (every character of every text node, whitespace included, an entity as one). Tags, comments,
/// scripts and styles do not count. Close enough for working out how far through the book a reader
/// is without loading every chapter.
+ (NSUInteger)textLengthOfChapterData:(NSData *)data;

@end

NS_ASSUME_NONNULL_END
