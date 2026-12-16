#import "RDBookCache.h"
#import "RDZipArchive.h"

static NSString *const kCompleteMarker = @".complete";

static BOOL IsPlainName(NSString *name) {
    return name.length > 0 && [name rangeOfString:@"/"].location == NSNotFound &&
           ![name isEqualToString:@".."] && ![name isEqualToString:@"."] &&
           [name rangeOfCharacterFromSet:[NSCharacterSet controlCharacterSet]].location ==
               NSNotFound;
}

@implementation RDBookCache

+ (instancetype)cacheAtPath:(NSString *)rootPath {
    RDBookCache *cache = [[RDBookCache alloc] init];
    cache->_rootPath = [rootPath copy];
    return cache;
}

- (NSString *)directoryForEPUBAtPath:(NSString *)epubPath
                          identifier:(NSString *)identifier
                               error:(NSError **)error {
    if (!IsPlainName(identifier)) {
        if (error)
            *error =
                [NSError errorWithDomain:RDZipErrorDomain
                                    code:RDZipErrorUnsafePath
                                userInfo:@{NSLocalizedDescriptionKey : @"Bad book identifier"}];
        return nil;
    }
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *directory = [_rootPath stringByAppendingPathComponent:identifier];
    if ([files fileExistsAtPath:[directory stringByAppendingPathComponent:kCompleteMarker]])
        return directory;

    NSString *partial = [directory stringByAppendingString:@".partial"];
    [files removeItemAtPath:partial error:NULL];
    [files removeItemAtPath:directory error:NULL]; // an unfinished earlier attempt
    NSError *failure = nil;
    RDZipArchive *archive = [RDZipArchive archiveAtPath:epubPath error:&failure];
    BOOL done = archive != nil &&
                [files createDirectoryAtPath:partial
                    withIntermediateDirectories:YES
                                     attributes:nil
                                          error:NULL] &&
                [archive extractToDirectory:partial error:&failure] &&
                [@"" writeToFile:[partial stringByAppendingPathComponent:kCompleteMarker]
                      atomically:YES
                        encoding:NSUTF8StringEncoding
                           error:NULL] &&
                [files moveItemAtPath:partial toPath:directory error:NULL];
    if (!done) {
        [files removeItemAtPath:partial error:NULL];
        if (error)
            *error =
                failure
                    ?: [NSError errorWithDomain:RDZipErrorDomain
                                           code:RDZipErrorIO
                                       userInfo:@{
                                           NSLocalizedDescriptionKey : @"Could not unpack the book"
                                       }];
        return nil;
    }
    return directory;
}

- (void)removeCacheForIdentifier:(NSString *)identifier {
    if (!IsPlainName(identifier))
        return;
    [[NSFileManager defaultManager]
        removeItemAtPath:[_rootPath stringByAppendingPathComponent:identifier]
                   error:NULL];
}

@end
