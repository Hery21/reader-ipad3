#import <UIKit/UIKit.h>

/// The size a PDF page shows at, in points, after its rotation.
CGSize RDPDFPageSize(CGPDFPageRef page);

/// Draws `page` whole into a picture `size` points across, at `scale`, on white. Call from one
/// thread at a time per document.
UIImage *RDRenderPDFPage(CGPDFPageRef page, CGSize size, CGFloat scale);

/// Draws only `region` (in the coordinates of the page shown `size` points big) of `page`, at
/// `scale`: a sharp piece of a zoomed-in page without drawing the whole page that big.
UIImage *RDRenderPDFPageRegion(CGPDFPageRef page, CGSize size, CGRect region, CGFloat scale);
