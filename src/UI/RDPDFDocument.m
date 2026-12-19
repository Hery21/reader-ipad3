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
@synthesize crop = _crop;

- (RDBox *)crop {
    [_lock lock];
    RDBox *crop = _crop;
    [_lock unlock];
    return crop;
}

- (void)setCrop:(RDBox *)crop {
    [_lock lock];
    _crop = crop;
    [_lock unlock];
}

+ (RDPDFDocument *)openAtPath:(NSString *)path {
    RDPDFDocument *document = [[RDPDFDocument alloc] init];
    return [document openAtPath:path allSizes:YES] ? document : nil;
}

+ (RDPDFDocument *)openForCoverAtPath:(NSString *)path {
    RDPDFDocument *document = [[RDPDFDocument alloc] init];
    return [document openAtPath:path allSizes:NO] ? document : nil;
}

- (BOOL)openAtPath:(NSString *)path allSizes:(BOOL)allSizes {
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
                for (int i = 0; i < (allSizes ? count : 1); i++) {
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

- (CGSize)fullSizeOfPage:(NSUInteger)page {
    return page < _pageCount ? _sizes[page] : CGSizeZero;
}

- (CGSize)sizeOfPage:(NSUInteger)page {
    CGSize size = [self fullSizeOfPage:page];
    RDBox *crop = self.crop;
    return crop ? CGSizeMake(size.width * (crop.x1 - crop.x0), size.height * (crop.y1 - crop.y0))
                : size;
}

/// The crop's top left corner and size in page points (the whole page when there is no crop).
- (fz_rect)cropRectOfPageBox:(fz_rect)box {
    if (!_crop)
        return box;
    double width = box.x1 - box.x0, height = box.y1 - box.y0;
    return fz_make_rect(box.x0 + _crop.x0 * width, box.y0 + _crop.y0 * height,
                        box.x0 + _crop.x1 * width, box.y0 + _crop.y1 * height);
}

- (RDBox *)detectCrop {
    NSMutableArray *boxes = [NSMutableArray array];
    [_lock lock];
    CFTimeInterval started = CACurrentMediaTime();
    NSUInteger skip = _pageCount > 8 ? 2 : 0; // covers and the like say little about the text
    NSUInteger available = _pageCount - 2 * skip, samples = MIN(available, (NSUInteger)24);
    for (NSUInteger i = 0; i < samples; i++) {
        NSUInteger index = skip + (samples > 1 ? i * (available - 1) / (samples - 1) : 0);
        fz_page *page = NULL;
        fz_pixmap *pixmap = NULL;
        fz_device *device = NULL;
        fz_var(page);
        fz_var(pixmap);
        fz_var(device);
        fz_try(_ctx) {
            page = fz_load_page(_ctx, _doc, (int)index);
            fz_rect box = fz_bound_page(_ctx, page);
            int width = 200;
            int height = (int)ceil(width * (box.y1 - box.y0) / (box.x1 - box.x0));
            float zoom = width / (box.x1 - box.x0);
            pixmap = fz_new_pixmap_with_bbox(_ctx, fz_device_gray(_ctx),
                                             fz_make_irect(0, 0, width, height), NULL, 0);
            fz_clear_pixmap_with_value(_ctx, pixmap, 0xff);
            device = fz_new_draw_device(_ctx, fz_identity, pixmap);
            fz_run_page(_ctx, page, device,
                        fz_concat(fz_translate(-box.x0, -box.y0), fz_scale(zoom, zoom)), NULL);
            fz_close_device(_ctx, device);
            NSMutableData *gray = [NSMutableData dataWithLength:(NSUInteger)width * height];
            for (int row = 0; row < height; row++)
                memcpy((unsigned char *)gray.mutableBytes + (size_t)row * width,
                       pixmap->samples + (size_t)row * pixmap->stride, (size_t)width);
            RDBox *found = [RDMargins contentBoxOfPixels:gray
                                                   width:(NSUInteger)width
                                                  height:(NSUInteger)height
                                               threshold:235
                                                  minInk:2];
            if (found)
                [boxes addObject:found];
        }
        fz_always(_ctx) {
            fz_drop_device(_ctx, device);
            fz_drop_page(_ctx, page);
            fz_drop_pixmap(_ctx, pixmap);
        }
        fz_catch(_ctx) {
            NSLog(@"RD pdf: could not sample page %lu: %s", (unsigned long)index + 1,
                  fz_caught_message(_ctx));
        }
    }
    [_lock unlock];
    RDBox *crop = [RDMargins cropFromSampleBoxes:boxes pad:0.012 minimumSamples:MIN(4, samples)];
    NSLog(@"RD pdf: margins from %lu pages in %.0f ms: %@", (unsigned long)samples,
          (CACurrentMediaTime() - started) * 1000,
          crop ? [NSString stringWithFormat:@"x %.3f-%.3f, y %.3f-%.3f", crop.x0, crop.x1, crop.y0,
                                            crop.y1]
               : @"nothing to trim");
    return crop;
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
        fz_rect box = [self cropRectOfPageBox:fz_bound_page(_ctx, page)];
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

/// Adds one character (two UTF-16 units for one beyond the basic plane) and its box.
static void AppendCharacter(NSMutableString *string, NSMutableData *boxes, int code,
                            const double *box) {
    unichar units[2];
    NSUInteger count = 1;
    if (code <= 0 || code == 0x7F || (code < 32 && code != '\t' && code != '\n'))
        code = code <= 0 ? 0xFFFD : ' ';
    if (code > 0xFFFF) {
        code -= 0x10000;
        units[0] = (unichar)(0xD800 + (code >> 10));
        units[1] = (unichar)(0xDC00 + (code & 0x3FF));
        count = 2;
    } else {
        units[0] = (unichar)code;
    }
    [string appendString:[NSString stringWithCharacters:units length:count]];
    for (NSUInteger i = 0; i < count; i++)
        [boxes appendBytes:box length:4 * sizeof(double)];
}

/// Adds an outline and what is under it to `entries`, in reading order. Called with the lock held.
- (void)addOutline:(fz_outline *)outline level:(NSUInteger)level to:(NSMutableArray *)entries {
    for (; outline; outline = outline->next) {
        int number = -1;
        fz_try(_ctx) {
            fz_location where = outline->page;
            if (where.page < 0 && outline->uri)
                where = fz_resolve_link(_ctx, _doc, outline->uri, NULL, NULL);
            number = fz_page_number_from_location(_ctx, _doc, where);
        }
        fz_catch(_ctx) {
            number = -1;
        }
        NSString *title = outline->title ? [NSString stringWithUTF8String:outline->title] : nil;
        [entries addObject:[[RDEPUBTOCEntry alloc]
                               initWithTitle:title.length ? title : @"Untitled"
                                        path:nil
                                    fragment:nil
                                       level:level
                                  spineIndex:number >= 0 && (NSUInteger)number < _pageCount
                                                 ? (NSUInteger)number
                                                 : NSNotFound]];
        [self addOutline:outline->down level:level + 1 to:entries];
    }
}

- (NSArray *)outlineEntries {
    NSMutableArray *entries = [NSMutableArray array];
    [_lock lock];
    fz_outline *outline = NULL;
    fz_var(outline);
    CFTimeInterval started = CACurrentMediaTime();
    fz_try(_ctx) {
        outline = fz_load_outline(_ctx, _doc);
        [self addOutline:outline level:0 to:entries];
    }
    fz_always(_ctx) {
        fz_drop_outline(_ctx, outline);
    }
    fz_catch(_ctx) {
        NSLog(@"RD pdf: could not read the contents: %s", fz_caught_message(_ctx));
    }
    [_lock unlock];
    NSLog(@"RD pdf: contents: %lu entries in %.0f ms", (unsigned long)entries.count,
          (CACurrentMediaTime() - started) * 1000);
    return entries;
}

- (RDPageText *)textOfPage:(NSUInteger)index {
    if (index >= _pageCount)
        return nil;
    RDPageText *result = nil;
    [_lock lock];
    fz_page *page = NULL;
    fz_stext_page *text = NULL;
    fz_var(page);
    fz_var(text);
    fz_try(_ctx) {
        page = fz_load_page(_ctx, _doc, (int)index);
        fz_rect bounds = [self cropRectOfPageBox:fz_bound_page(_ctx, page)];
        fz_stext_options options = {0};
        text = fz_new_stext_page_from_page(_ctx, page, &options);
        NSMutableString *string = [NSMutableString string];
        NSMutableData *boxes = [NSMutableData data];
        const double none[4] = {0, 0, 0, 0};
        for (fz_stext_block *block = text->first_block; block; block = block->next) {
            if (block->type != FZ_STEXT_BLOCK_TEXT)
                continue;
            for (fz_stext_line *line = block->u.t.first_line; line; line = line->next) {
                for (fz_stext_char *c = line->first_char; c; c = c->next) {
                    fz_rect rect = fz_rect_from_quad(c->quad);
                    double box[4] = {rect.x0 - bounds.x0, rect.y0 - bounds.y0, rect.x1 - bounds.x0,
                                     rect.y1 - bounds.y0};
                    AppendCharacter(string, boxes, c->c, box);
                }
                AppendCharacter(string, boxes, '\n', none); // the end of a line
            }
            AppendCharacter(string, boxes, '\n', none); // and a gap after a block
        }
        result = [RDPageText pageTextWithString:string boxes:boxes];
    }
    fz_always(_ctx) {
        fz_drop_stext_page(_ctx, text);
        fz_drop_page(_ctx, page);
    }
    fz_catch(_ctx) {
        NSLog(@"RD pdf: could not read the text of page %lu: %s", (unsigned long)index + 1,
              fz_caught_message(_ctx));
        result = nil;
    }
    [_lock unlock];
    return result;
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
