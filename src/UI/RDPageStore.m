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
