#import "RDPageStore.h"

@interface RDPageStore ()
@property (nonatomic, copy) NSString *root;
@property (nonatomic, strong) NSCache *memory;
@property (nonatomic) dispatch_queue_t queue; // disk writes, one at a time, off the main thread
@end

@implementation RDPageStore

- (instancetype)initWithRootPath:(NSString *)rootPath {
    if ((self = [super init])) {
        _root = [rootPath copy];
        _memory = [NSCache new];
        _memory.totalCostLimit = 64 * 1024 * 1024;
        _queue = dispatch_queue_create("rd.pagestore", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (NSString *)pathForKey:(NSString *)key {
    return [self.root stringByAppendingPathComponent:key];
}

- (UIImage *)imageForKey:(NSString *)key {
    UIImage *image = [self.memory objectForKey:key];
    if (image)
        return image;
    NSData *data = [NSData dataWithContentsOfFile:[self pathForKey:key]];
    image = data ? [UIImage imageWithData:data scale:[UIScreen mainScreen].scale] : nil;
    if (image)
        [self.memory setObject:image forKey:key cost:[self costOf:image]];
    return image;
}

- (BOOL)hasImageForKey:(NSString *)key {
    return [self.memory objectForKey:key] != nil ||
           [[NSFileManager defaultManager] fileExistsAtPath:[self pathForKey:key]];
}

- (NSUInteger)costOf:(UIImage *)image {
    return (NSUInteger)(image.size.width * image.size.height * image.scale * image.scale * 4);
}

- (void)storeImage:(UIImage *)image forKey:(NSString *)key {
    [self.memory setObject:image forKey:key cost:[self costOf:image]];
    NSString *path = [self pathForKey:key];
    dispatch_async(self.queue, ^{
        NSData *jpeg = UIImageJPEGRepresentation(image, 0.6);
        NSFileManager *files = [NSFileManager defaultManager];
        if (jpeg && [files createDirectoryAtPath:[path stringByDeletingLastPathComponent]
                        withIntermediateDirectories:YES
                                         attributes:nil
                                              error:NULL])
            [jpeg writeToFile:path atomically:YES];
    });
}

+ (UIImage *)captureView:(UIView *)view {
    CGSize size = view.bounds.size;
    UIGraphicsBeginImageContextWithOptions(size, YES, 0);
    [view drawViewHierarchyInRect:CGRectMake(0, 0, size.width, size.height) afterScreenUpdates:NO];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (RDPaintResult)checkPicture:(UIImage *)image background:(UIColor *)background {
    enum { kGrid = 16 };
    uint8_t cells[kGrid * kGrid * 4];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context =
        CGBitmapContextCreate(cells, kGrid, kGrid, 8, kGrid * 4, space,
                              kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (!context || !image.CGImage) {
        if (context)
            CGContextRelease(context);
        return RDPaintResultBadMargins;
    }
    CGContextSetInterpolationQuality(
        context, kCGInterpolationMedium); // averages the page down into the grid
    CGContextDrawImage(context, CGRectMake(0, 0, kGrid, kGrid), image.CGImage);
    CGContextRelease(context);
    CGFloat red = 0, green = 0, blue = 0, alpha = 0;
    [background getRed:&red green:&green blue:&blue alpha:&alpha];
    return [RDPaintCheck checkGrid:[NSData dataWithBytes:cells length:sizeof cells]
                           columns:kGrid
                              rows:kGrid
                     backgroundRed:(uint8_t)lround(red * 255)
                             green:(uint8_t)lround(green * 255)
                              blue:(uint8_t)lround(blue * 255)];
}

- (void)storeMarkerForKey:(NSString *)key {
    NSString *path = [self pathForKey:key];
    dispatch_async(self.queue, ^{
        NSFileManager *files = [NSFileManager defaultManager];
        if ([files createDirectoryAtPath:[path stringByDeletingLastPathComponent]
                withIntermediateDirectories:YES
                                 attributes:nil
                                      error:NULL])
            [[NSData data] writeToFile:path atomically:YES];
    });
}

- (void)removeOtherLayoutsInBookFolder:(NSString *)bookFolder keeping:(NSString *)layoutFolder {
    NSString *book = [self pathForKey:bookFolder], *keep = [layoutFolder lastPathComponent];
    dispatch_async(self.queue, ^{
        NSFileManager *files = [NSFileManager defaultManager];
        for (NSString *name in [files contentsOfDirectoryAtPath:book error:NULL]) {
            if (![name isEqualToString:keep])
                [files removeItemAtPath:[book stringByAppendingPathComponent:name] error:NULL];
        }
    });
}

@end
