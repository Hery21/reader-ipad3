#import "RDCoverLoader.h"
#import "RDLaunchLog.h"
#import "RDLibraryTheme.h"
#import "RDPDFDocument.h"
#import <QuartzCore/QuartzCore.h>

@interface RDCoverLoader ()
@property (nonatomic, strong) RDLibrary *library;
@property (nonatomic, strong) NSCache *cache; // "id@width" -> UIImage
@property (nonatomic, strong) dispatch_queue_t queue;
@end

@implementation RDCoverLoader

- (instancetype)initWithLibrary:(RDLibrary *)library {
    if ((self = [super init])) {
        _library = library;
        _cache = [[NSCache alloc] init];
        _cache.totalCostLimit = 24 * 1024 * 1024;
        _queue = dispatch_queue_create("dev.local.reader.covers", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

static NSString *Key(RDBook *book, CGSize size) {
    return [NSString stringWithFormat:@"%@@%.0fx%.0f", book.identifier, size.width, size.height];
}

- (void)forgetBook:(RDBook *)book {
    [self.cache removeAllObjects]; // keys carry sizes; deleting a book is rare
}

/// A stand-in cover: a flat colour chosen from the book's id, a sun over two hills, the title.
static UIImage *DrawnCover(RDBook *book, CGSize size, CGFloat corner) {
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
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    CGRect box = CGRectMake(0, 0, size.width, size.height);
    [[UIBezierPath bezierPathWithRoundedRect:box cornerRadius:corner] addClip];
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

/// A PDF's cover: its first page, drawn about `size` points big. Nil if it cannot be read.
static UIImage *FirstPageOfPDF(NSString *path, CGSize size) {
    if (!path)
        return nil;
    RDPDFDocument *document = [RDPDFDocument openForCoverAtPath:path];
    if (!document)
        return nil;
    CGSize page = [document sizeOfPage:0];
    if (page.width < 1 || page.height < 1)
        return nil;
    // The page fills the cover's width; what hangs below is cut off.
    CGSize whole = CGSizeMake(size.width, size.width * page.height / page.width);
    return [document imageOfPage:0
                            size:whole
                          region:CGRectMake(0, 0, size.width, MIN(size.height, whole.height))
                           scale:[UIScreen mainScreen].scale
                             ink:0x000000
                           paper:0xFFFFFF
                          corner:0];
}

/// `image` filled into `size` (cropped to fit), with rounded corners.
static UIImage *Fitted(UIImage *image, CGSize size, CGFloat corner) {
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height)
                                cornerRadius:corner] addClip];
    CGFloat scale = MAX(size.width / image.size.width, size.height / image.size.height);
    CGSize drawn = CGSizeMake(image.size.width * scale, image.size.height * scale);
    [image drawInRect:CGRectMake((size.width - drawn.width) / 2, (size.height - drawn.height) / 2,
                                 drawn.width, drawn.height)];
    UIImage *cover = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return cover;
}

- (void)coverForBook:(RDBook *)book
                size:(CGSize)size
              corner:(CGFloat)corner
                done:(void (^)(UIImage *))done {
    NSString *key = Key(book, size);
    UIImage *cached = [self.cache objectForKey:key];
    if (cached) {
        done(cached);
        return;
    }
    NSString *pdfPath = book.format == RDBookFormatPDF ? [self.library filePathForBook:book] : nil;
    NSString *folder = [self.library.rootPath stringByAppendingPathComponent:@"Covers"];
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.queue, ^{
        // Looked for now, not when asked: an earlier request for this book may have made the file.
        NSString *path = [weakSelf.library coverPathForBook:book];
        UIImage *image = path ? [UIImage imageWithContentsOfFile:path] : nil;
        if (!image && pdfPath) {
            // A PDF's first page is drawn once, at a size good for any cell, and kept as a file
            // like an EPUB's cover, so the library opens without touching the PDF again.
            CFTimeInterval started = CACurrentMediaTime();
            image = FirstPageOfPDF(pdfPath, CGSizeMake(400, 600));
            NSLog(@"RD covers: drew the PDF cover of %@ in %.0f ms", book.title,
                  (CACurrentMediaTime() - started) * 1000);
            NSData *jpeg = image ? UIImageJPEGRepresentation(image, 0.85) : nil;
            if (jpeg) {
                [[NSFileManager defaultManager] createDirectoryAtPath:folder
                                          withIntermediateDirectories:YES
                                                           attributes:nil
                                                                error:NULL];
                [jpeg
                    writeToFile:[folder stringByAppendingPathComponent:
                                            [book.identifier stringByAppendingPathExtension:@"jpg"]]
                     atomically:YES];
            }
        }
        UIImage *cover = image ? Fitted(image, size, corner) : DrawnCover(book, size, corner);
        dispatch_async(dispatch_get_main_queue(), ^{
            RDLaunchLog([@"cover ready: " stringByAppendingString:book.title]);
            [weakSelf.cache setObject:cover
                               forKey:key
                                 cost:(NSUInteger)(size.width * size.height * 4 * 4)];
            done(cover);
        });
    });
}

@end
