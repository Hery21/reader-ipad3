#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Prepares a chapter's XHTML for the web view.
///
/// It is loaded as HTML, not XML, so a book with sloppy markup still shows, and always in standards
/// mode. Our stylesheet goes into the head and our scripts at the end of the body, where the whole
/// chapter already exists. Nothing inside the body changes, so text offsets (see web/anchor.js) are
/// the same as in the original.
@interface RDChapterHTML : NSObject

/// `data` is read as UTF-8, or Latin-1 if it is not valid UTF-8. `scriptNames` are script URLs
/// relative to the page.
+ (NSString *)htmlFromChapterData:(NSData *)data
                              css:(NSString *)css
                      scriptNames:(NSArray<NSString *> *)scriptNames;

/// About how many characters of text the chapter's body holds, counted the way the page counts them
/// (every character of every text node, whitespace included, an entity as one). Tags, comments,
/// scripts and styles do not count. Close enough for working out how far through the book a reader
/// is without loading every chapter.
+ (NSUInteger)textLengthOfChapterData:(NSData *)data;

@end

NS_ASSUME_NONNULL_END
