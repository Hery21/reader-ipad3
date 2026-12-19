#import "RDPDFDocument.h"
#import <QuartzCore/QuartzCore.h>
#include <mupdf/fitz.h>

@interface RDPDFDocument () {
    fz_context *_ctx;
    fz_document *_doc;
    NSLock *_lock;
    CGSize *_sizes;
    NSUInteger _pageCount;
}
@end

@implementation RDPDFDocument

@synthesize pageCount = _pageCount;

+ (RDPDFDocument *)openAtPath:(NSString *)path {
    RDPDFDocument *document = [[RDPDFDocument alloc] init];
    return [document openAtPath:path] ? document : nil;
}

- (BOOL)openAtPath:(NSString *)path {
    _lock = [[NSLock alloc] init];
    _ctx = fz_new_context(NULL, NULL, 32 * 1024 * 1024);
    if (!_ctx)
        return NO;
    CFTimeInterval start = CACurrentMediaTime(), opened = start;
    BOOL ok = NO;
    fz_try(_ctx) {
        fz_register_document_handlers(_ctx);
        _doc = fz_open_document(_ctx, path.fileSystemRepresentation);
        if (!fz_needs_password(_ctx, _doc)) {
            int count = fz_count_pages(_ctx, _doc);
            opened = CACurrentMediaTime();
            if (count > 0) {
                _sizes = calloc((size_t)count, sizeof(CGSize));
                for (int i = 0; i < count; i++) {
                    fz_page *page = fz_load_page(_ctx, _doc, i);
                    fz_rect box = fz_bound_page(_ctx, page);
                    _sizes[i] = CGSizeMake(box.x1 - box.x0, box.y1 - box.y0);
                    fz_drop_page(_ctx, page);
                }
                _pageCount = (NSUInteger)count;
                ok = YES;
            }
        }
    }
    fz_catch(_ctx) {
        NSLog(@"RD pdf: could not open %@: %s", path.lastPathComponent, fz_caught_message(_ctx));
    }
    NSLog(@"RD pdf: opened %@: %lu pages, open %.0f ms, sizes %.0f ms", path.lastPathComponent,
          (unsigned long)_pageCount, (opened - start) * 1000,
          (CACurrentMediaTime() - opened) * 1000);
    return ok;
}

- (void)dealloc {
    [_lock lock];
    if (_ctx) {
        fz_drop_document(_ctx, _doc);
        fz_drop_context(_ctx);
    }
    free(_sizes);
    [_lock unlock];
}

- (CGSize)sizeOfPage:(NSUInteger)page {
    return page < _pageCount ? _sizes[page] : CGSizeZero;
}

/// Rounds the four corners of an RGBA picture `radius` pixels, with a one pixel soft edge. The
/// colours are premultiplied by the alpha, as the picture is stored.
static void RoundCorners(unsigned char *samples, int stride, int width, int height, int radius) {
    if (radius <= 0 || radius * 2 > width || radius * 2 > height)
        return;
    for (int y = 0; y < radius; y++) {
        for (int x = 0; x < radius; x++) {
            double dx = radius - x - 0.5, dy = radius - y - 0.5;
            double coverage = radius - sqrt(dx * dx + dy * dy) + 0.5;
            if (coverage >= 1)
                continue;
            if (coverage < 0)
                coverage = 0;
            int xs[2] = {x, width - 1 - x}, ys[2] = {y, height - 1 - y};
            for (int i = 0; i < 2; i++) {
                for (int j = 0; j < 2; j++) {
                    unsigned char *pixel = samples + (size_t)ys[j] * stride + (size_t)xs[i] * 4;
                    pixel[0] = (unsigned char)(pixel[0] * coverage);
                    pixel[1] = (unsigned char)(pixel[1] * coverage);
                    pixel[2] = (unsigned char)(pixel[2] * coverage);
                    pixel[3] = (unsigned char)(255 * coverage);
                }
            }
        }
    }
}

- (UIImage *)imageOfPage:(NSUInteger)index
                    size:(CGSize)size
                  region:(CGRect)region
                   scale:(CGFloat)scale
                     ink:(unsigned)ink
                   paper:(unsigned)paper
                  corner:(CGFloat)corner {
    if (index >= _pageCount || size.width < 1 || size.height < 1 || CGRectIsEmpty(region))
        return nil;
    UIImage *image = nil;
    [_lock lock];
    fz_page *page = NULL;
    fz_pixmap *pixmap = NULL;
    fz_device *device = NULL;
    fz_var(page);
    fz_var(pixmap);
    fz_var(device);
    fz_try(_ctx) {
        page = fz_load_page(_ctx, _doc, (int)index);
        fz_rect box = fz_bound_page(_ctx, page);
        float zoomX = size.width * scale / (box.x1 - box.x0);
        float zoomY = size.height * scale / (box.y1 - box.y0);
        fz_matrix matrix = fz_concat(fz_translate(-box.x0, -box.y0), fz_scale(zoomX, zoomY));
        matrix =
            fz_concat(matrix, fz_translate(-region.origin.x * scale, -region.origin.y * scale));
        int width = (int)ceil(region.size.width * scale);
        int height = (int)ceil(region.size.height * scale);
        // RGB with an alpha channel (opaque white to start with) so the corners can be rounded.
        pixmap = fz_new_pixmap_with_bbox(_ctx, fz_device_rgb(_ctx),
                                         fz_make_irect(0, 0, width, height), NULL, 1);
        fz_clear_pixmap_with_value(_ctx, pixmap, 0xff);
        device = fz_new_draw_device(_ctx, fz_identity, pixmap);
        fz_run_page(_ctx, page, device, matrix, NULL);
        fz_close_device(_ctx, device);
        if (ink != 0x000000 || paper != 0xFFFFFF)
            fz_tint_pixmap(_ctx, pixmap, (int)ink, (int)paper);
        BOOL rounded = corner > 0;
        if (rounded)
            RoundCorners(pixmap->samples, (int)pixmap->stride, width, height,
                         (int)(corner * scale + 0.5));
        CFDataRef data =
            CFDataCreate(NULL, pixmap->samples, (CFIndex)pixmap->stride * (CFIndex)height);
        CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
        CGColorSpaceRef colours = CGColorSpaceCreateDeviceRGB();
        CGImageRef picture =
            CGImageCreate((size_t)width, (size_t)height, 8, 32, (size_t)pixmap->stride, colours,
                          (rounded ? kCGImageAlphaPremultipliedLast : kCGImageAlphaNoneSkipLast) |
                              kCGBitmapByteOrderDefault,
                          provider, NULL, false, kCGRenderingIntentDefault);
        image = [UIImage imageWithCGImage:picture scale:scale orientation:UIImageOrientationUp];
        CGImageRelease(picture);
        CGColorSpaceRelease(colours);
        CGDataProviderRelease(provider);
        CFRelease(data);
    }
    fz_always(_ctx) {
        fz_drop_device(_ctx, device);
        fz_drop_page(_ctx, page);
        fz_drop_pixmap(_ctx, pixmap);
    }
    fz_catch(_ctx) {
        NSLog(@"RD pdf: could not draw page %lu: %s", (unsigned long)index + 1,
              fz_caught_message(_ctx));
        image = nil;
    }
    [_lock unlock];
    return image;
}

- (UIImage *)imageOfPage:(NSUInteger)page
                    size:(CGSize)size
                   scale:(CGFloat)scale
                     ink:(unsigned)ink
                   paper:(unsigned)paper
                  corner:(CGFloat)corner {
    return [self imageOfPage:page
                        size:size
                      region:CGRectMake(0, 0, size.width, size.height)
                       scale:scale
                         ink:ink
                       paper:paper
                      corner:corner];
}

@end
