#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The `page` that means "the last page of the chapter", whatever its number turns out to be: the
/// picture shown on the empty screen before a chapter is the previous chapter's last page, which is
/// known before the page count is.
extern const NSInteger RDPageLast;

/// The `page` that names a marker, not a picture: every page of the chapter has been drawn and
/// saved.
extern const NSInteger RDPageDone;

/// Where the picture of one page is kept, relative to the page cache folder:
///   <book>/<layout>-<width>x<height>/<chapter>-<page>.jpg
/// A picture is only good for the layout and screen size it was taken with, so both are in the
/// path.
@interface RDPageKey : NSObject

+ (NSString *)pathForBook:(NSString *)bookIdentifier
                   layout:(NSString *)layout
                    width:(double)width
                   height:(double)height
                  chapter:(NSUInteger)chapter
                     page:(NSInteger)page;

/// The folder (relative) holding every page for one book and layout, so a stale layout can be
/// removed as a whole.
+ (NSString *)layoutFolderForBook:(NSString *)bookIdentifier
                           layout:(NSString *)layout
                            width:(double)width
                           height:(double)height;

@end

NS_ASSUME_NONNULL_END
