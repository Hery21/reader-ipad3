#import "RDEPUBPackage.h"
#import "RDPageText.h"
#import <UIKit/UIKit.h>

/// A PDF opened with MuPDF: its page sizes, and pages drawn in a theme's ink and paper. Safe to
/// call from any thread, one call at a time (a lock inside keeps them in turn); drawing is the slow
/// part, so do it on a background queue.
@interface RDPDFDocument : NSObject

/// Nil if the file cannot be read, has no pages, or needs a password.
+ (RDPDFDocument *)openAtPath:(NSString *)path;
/// The same, but reads only the first page's size (quick for a long book): for a cover. Other pages
/// can still be drawn; `sizeOfPage:` is empty for them.
+ (RDPDFDocument *)openForCoverAtPath:(NSString *)path;

@property (nonatomic, readonly) NSUInteger pageCount;
/// The page's size in PDF points, after its rotation. Read when the document was opened.
- (CGSize)sizeOfPage:(NSUInteger)page;

/// Draws `region` of page `page` into a picture. `size` is how big the whole page is shown, in
/// points; `region` is the part wanted, in the coordinates of that size; `scale` is pixels per
/// point. Black on the page becomes `ink` and white becomes `paper` (0xRRGGBB; 0x000000 and
/// 0xFFFFFF leave it as it is). With `corner` above 0 the picture's four corners are rounded that
/// many points (for a whole page; the corners are transparent). Nil if the page cannot be drawn.
- (UIImage *)imageOfPage:(NSUInteger)page
                    size:(CGSize)size
                  region:(CGRect)region
                   scale:(CGFloat)scale
                     ink:(unsigned)ink
                   paper:(unsigned)paper
                  corner:(CGFloat)corner;

/// The whole page.
- (UIImage *)imageOfPage:(NSUInteger)page
                    size:(CGSize)size
                   scale:(CGFloat)scale
                     ink:(unsigned)ink
                   paper:(unsigned)paper
                  corner:(CGFloat)corner;

/// The PDF's own table of contents, flattened in order with each entry's nesting level and the page
/// it goes to (as `spineIndex`; NSNotFound for a heading that goes nowhere). Empty if it has none.
/// Slow for a long book (about a second for 466 pages): call it from a background queue.
- (NSArray<RDEPUBTOCEntry *> *)outlineEntries;

/// The page's text with where each character is, in page points from the page's top left. Nil if
/// it cannot be read; a page with no text (a picture) gives an empty RDPageText.
- (RDPageText *)textOfPage:(NSUInteger)page;
@end
