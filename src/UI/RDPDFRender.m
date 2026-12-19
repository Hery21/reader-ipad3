#import "RDPDFRender.h"

CGSize RDPDFPageSize(CGPDFPageRef page) {
    CGRect box = CGPDFPageGetBoxRect(page, kCGPDFCropBox);
    int rotation = CGPDFPageGetRotationAngle(page) % 180;
    return rotation ? CGSizeMake(box.size.height, box.size.width) : box.size;
}

UIImage *RDRenderPDFPageRegion(CGPDFPageRef page, CGSize size, CGRect region, CGFloat scale) {
    CGSize pageSize = RDPDFPageSize(page);
    UIGraphicsBeginImageContextWithOptions(region.size, YES, scale);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextFillRect(context, CGRectMake(0, 0, region.size.width, region.size.height));
    CGContextTranslateCTM(context, -region.origin.x, -region.origin.y);
    CGContextTranslateCTM(context, 0, size.height);
    CGContextScaleCTM(context, 1, -1);
    CGContextScaleCTM(context, size.width / pageSize.width, size.height / pageSize.height);
    // At its own size the drawing transform only handles the page's rotation and offset; the
    // scale above makes it fill the picture (the transform alone never scales up).
    CGContextConcatCTM(context, CGPDFPageGetDrawingTransform(
                                    page, kCGPDFCropBox,
                                    CGRectMake(0, 0, pageSize.width, pageSize.height), 0, true));
    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    CGContextDrawPDFPage(context, page);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

UIImage *RDRenderPDFPage(CGPDFPageRef page, CGSize size, CGFloat scale) {
    return RDRenderPDFPageRegion(page, size, CGRectMake(0, 0, size.width, size.height), scale);
}
