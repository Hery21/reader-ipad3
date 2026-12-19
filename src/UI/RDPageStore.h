#import "RDPaintCheck.h"
#import <UIKit/UIKit.h>

/// Pictures of pages, kept in memory and on disk (as JPEG, written in the background). The reader
/// shows a picture the moment a page comes into view, while the live page behind it finishes
/// painting. Keys come from RDPageKey. The cache can be deleted at any time: a missing picture just
/// means the page paints the slow way.
@interface RDPageStore : NSObject
- (instancetype)initWithRootPath:(NSString *)rootPath;
- (UIImage *)imageForKey:(NSString *)key;
- (BOOL)hasImageForKey:(NSString *)key;
- (void)storeImage:(UIImage *)image forKey:(NSString *)key;
/// Deletes the other layouts' pictures of this book (everything under `bookFolder` except
/// `layoutFolder`), since a picture is only good for the layout it was taken with. Both are paths
/// relative to the root.
- (void)removeOtherLayoutsInBookFolder:(NSString *)bookFolder keeping:(NSString *)layoutFolder;
/// A picture of what `view` shows right now (at screen scale).
+ (UIImage *)captureView:(UIView *)view;
/// Whether a picture is a finished page: clean margins in `background`, and something written
/// inside them. See RDPaintCheck.
+ (RDPaintResult)checkPicture:(UIImage *)image background:(UIColor *)background;
/// Writes an empty marker file at `key` (see RDPageDone).
- (void)storeMarkerForKey:(NSString *)key;
@end
