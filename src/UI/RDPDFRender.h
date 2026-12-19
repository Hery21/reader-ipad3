#import <UIKit/UIKit.h>

/// The size a PDF page shows at, in points, after its rotation.
CGSize RDPDFPageSize(CGPDFPageRef page);

/// Draws `page` whole into a picture `size` points across, at `scale`, on white. Call from one
/// thread at a time per document.
UIImage *RDRenderPDFPage(CGPDFPageRef page, CGSize size, CGFloat scale);
