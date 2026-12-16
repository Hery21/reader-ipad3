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

@end

NS_ASSUME_NONNULL_END
