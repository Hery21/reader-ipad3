#import "RDCoverLoader.h"
#import "RDLaunchLog.h"
#import "RDLibraryTheme.h"
#import "RDPDFDocument.h"
#import <ImageIO/ImageIO.h>
#import <QuartzCore/QuartzCore.h>

@interface RDCoverLoader ()
@property (nonatomic, strong) RDLibrary *library;
@property (nonatomic, strong) NSCache *cache;             // book id -> UIImage
@property (nonatomic, strong) dispatch_queue_t makeQueue; // makes thumbnails, one at a time
@property (nonatomic, strong)
    NSMutableDictionary *waiting;             // book id -> blocks to call (main thread)
@property (nonatomic, copy) NSString *folder; // where the thumbnails are kept
@end

/// Every cover is made once at this size (points; 2 pixels each) and shown scaled to any cell: no
/// redrawing when the screen turns or the view changes between grid, list and card.
static const CGSize kCoverSize = {170, 255};
static const CGFloat kCoverScale = 2;

@implementation RDCoverLoader

- (instancetype)initWithLibrary:(RDLibrary *)library {
    if ((self = [super init])) {
        _library = library;
        _cache = [[NSCache alloc] init];
        _cache.totalCostLimit = 24 * 1024 * 1024;
        _makeQueue = dispatch_queue_create("dev.local.reader.covers", DISPATCH_QUEUE_SERIAL);
        _waiting = [NSMutableDictionary dictionary];
        // Thumbnails are only a saving of work, so they live where the system may clear them.
        _folder = [[NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES)
            firstObject] stringByAppendingPathComponent:@"Covers"];
        [[NSFileManager defaultManager] createDirectoryAtPath:_folder
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:NULL];
    }
    return self;
}

- (NSString *)thumbnailPathForBook:(RDBook *)book {
    return [[self.folder stringByAppendingPathComponent:book.identifier]
        stringByAppendingPathExtension:@"jpg"];
}

- (void)forgetBook:(RDBook *)book {
    [self.cache removeObjectForKey:book.identifier];
    [[NSFileManager defaultManager] removeItemAtPath:[self thumbnailPathForBook:book] error:NULL];
}

/// A stand-in cover: a flat colour chosen from the book's id, a sun over two hills, the title.
static UIImage *DrawnCover(RDBook *book, CGSize size) {
    static const unsigned palette[] = {0xF6B53C, 0x2B6CB0, 0x2F7D4F, 0xF4A58A, 0xF08A24, 0x6B4C9A};
    static const BOOL darkText[] = {YES, NO, NO, YES, NO, NO};
    NSUInteger which = book.identifier.hash % 6;
    UIColor *sky = [RDLibraryTheme colorFromHex:palette[which]];
    CGFloat r, g, b, a;
    [sky getRed:&r green:&g blue:&b alpha:&a];
    UIColor *hill = [UIColor colorWithRed:r * 0.72 green:g * 0.72 blue:b * 0.72 alpha:1];
    UIColor *farHill = [UIColor colorWithRed:r * 0.86 green:g * 0.86 blue:b * 0.86 alpha:1];
    UIColor *sun = [UIColor colorWithRed:r + (1 - r) * 0.6
                                   green:g + (1 - g) * 0.6
                                    blue:b + (1 - b) * 0.6
                                   alpha:1];
    UIGraphicsBeginImageContextWithOptions(size, YES, kCoverScale);
    CGRect box = CGRectMake(0, 0, size.width, size.height);
    [sky setFill];
    UIRectFill(box);
    [sun setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(size.width * 0.52, size.height * 0.42,
                                                       size.width * 0.26, size.width * 0.26)] fill];
    for (int i = 0; i < 2; i++) {
        CGFloat top = size.height * (i ? 0.78 : 0.68);
        UIBezierPath *path = [UIBezierPath bezierPath];
        [path moveToPoint:CGPointMake(0, size.height)];
        [path addLineToPoint:CGPointMake(0, top + size.height * 0.05)];
        [path addCurveToPoint:CGPointMake(size.width, top)
                controlPoint1:CGPointMake(size.width * (i ? 0.2 : 0.4), top - size.height * 0.1)
                controlPoint2:CGPointMake(size.width * (i ? 0.6 : 0.7), top + size.height * 0.08)];
        [path addLineToPoint:CGPointMake(size.width, size.height)];
        [path closePath];
        [(i ? hill : farHill) setFill];
        [path fill];
    }
    NSMutableParagraphStyle *left = [[NSMutableParagraphStyle alloc] init];
    left.alignment = NSTextAlignmentLeft;
    left.lineBreakMode = NSLineBreakByWordWrapping;
    UIColor *ink = darkText[which] ? [RDLibraryTheme colorFromHex:0x242833] : [UIColor whiteColor];
    [book.title drawInRect:CGRectMake(size.width * 0.1, size.height * 0.07, size.width * 0.8,
                                      size.height * 0.4)
            withAttributes:@{
                NSFontAttributeName : [UIFont fontWithName:@"Georgia-Bold"
                                                      size:MAX(11, size.width * 0.13)],
                NSForegroundColorAttributeName : ink,
                NSParagraphStyleAttributeName : left
            }];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

/// A PDF's cover: its first page, filling the width of `size`; what hangs below is cut off. Nil if
/// it cannot be read.
static UIImage *FirstPageOfPDF(NSString *path, CGSize size) {
    if (!path)
        return nil;
    RDPDFDocument *document = [RDPDFDocument openForCoverAtPath:path];
    if (!document)
        return nil;
    CGSize page = [document sizeOfPage:0];
    if (page.width < 1 || page.height < 1)
        return nil;
    CGSize whole = CGSizeMake(size.width, size.width * page.height / page.width);
    return [document imageOfPage:0
                            size:whole
                          region:CGRectMake(0, 0, size.width, MIN(size.height, whole.height))
                           scale:kCoverScale
                             ink:0x000000
                           paper:0xFFFFFF
                          corner:0];
}

/// `image` filled into `size` (cropped to fit), opaque.
static UIImage *Fitted(UIImage *image, CGSize size) {
    UIGraphicsBeginImageContextWithOptions(size, YES, kCoverScale);
    CGFloat scale = MAX(size.width / image.size.width, size.height / image.size.height);
    CGSize drawn = CGSizeMake(image.size.width * scale, image.size.height * scale);
    [image drawInRect:CGRectMake((size.width - drawn.width) / 2, (size.height - drawn.height) / 2,
                                 drawn.width, drawn.height)];
    UIImage *cover = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return cover;
}

/// A picture file decoded right now, on this thread (a plain UIImage decodes later, when it is
/// first drawn, which would be on the main thread).
static UIImage *DecodedImageAtPath(NSString *path) {
    CGImageSourceRef source =
        CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    if (!source)
        return nil;
    CGImageRef picture = CGImageSourceCreateImageAtIndex(
        source, 0,
        (__bridge CFDictionaryRef)
            @{(id)kCGImageSourceShouldCacheImmediately : @YES});
    CFRelease(source);
    if (!picture)
        return nil;
    UIImage *image = [UIImage imageWithCGImage:picture
                                         scale:kCoverScale
                                   orientation:UIImageOrientationUp];
    CGImageRelease(picture);
    return image;
}

/// Makes the thumbnail from the book's own cover file, its PDF's first page, or a drawn stand-in,
/// and keeps it. Runs on `makeQueue`.
- (UIImage *)makeThumbnailForBook:(RDBook *)book {
    NSString *source = [self.library coverPathForBook:book];
    UIImage *image = source ? [UIImage imageWithContentsOfFile:source] : nil;
    if (!image && book.format == RDBookFormatPDF) {
        CFTimeInterval started = CACurrentMediaTime();
        image = FirstPageOfPDF([self.library filePathForBook:book], kCoverSize);
        NSLog(@"RD covers: drew the PDF cover of %@ in %.0f ms", book.title,
              (CACurrentMediaTime() - started) * 1000);
    }
    UIImage *cover = image ? Fitted(image, kCoverSize) : DrawnCover(book, kCoverSize);
    NSData *jpeg = UIImageJPEGRepresentation(cover, 0.88);
    if (jpeg)
        [jpeg writeToFile:[self thumbnailPathForBook:book] atomically:YES];
    return cover;
}

- (void)coverForBook:(RDBook *)book done:(void (^)(UIImage *))done {
    NSString *identifier = book.identifier;
    UIImage *cached = [self.cache objectForKey:identifier];
    if (cached) {
        done(cached);
        return;
    }
    NSMutableArray *callbacks = self.waiting[identifier];
    if (callbacks) { // already being made: wait for that one
        [callbacks addObject:[done copy]];
        return;
    }
    self.waiting[identifier] = [NSMutableArray arrayWithObject:[done copy]];
    NSString *thumbnail = [self thumbnailPathForBook:book];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        UIImage *cover = DecodedImageAtPath(thumbnail);
        __block UIImage *made = nil;
        if (!cover) {
            dispatch_sync(weakSelf.makeQueue, ^{
                made = [weakSelf makeThumbnailForBook:book];
            });
            cover = made;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            RDLaunchLog([@"cover ready: " stringByAppendingString:book.title]);
            [weakSelf.cache setObject:cover
                               forKey:identifier
                                 cost:(NSUInteger)(kCoverSize.width * kCoverSize.height * 16)];
            NSArray *blocks = weakSelf.waiting[identifier];
            [weakSelf.waiting removeObjectForKey:identifier];
            for (void (^block)(UIImage *) in blocks)
                block(cover);
        });
    });
}

@end
