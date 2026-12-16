#import "RDInbox.h"

@implementation RDInboxResult

@synthesize fileName = _fileName;
@synthesize book = _book;
@synthesize isNew = _isNew;
@synthesize error = _error;

- (instancetype)initWithFileName:(NSString *)fileName
                            book:(RDBook *)book
                           isNew:(BOOL)isNew
                           error:(NSError *)error {
    if ((self = [super init])) {
        _fileName = [fileName copy];
        _book = book;
        _isNew = isNew;
        _error = error;
    }
    return self;
}

@end

@implementation RDInbox

+ (NSArray *)importFolderAtPath:(NSString *)folder intoLibrary:(RDLibrary *)library {
    NSFileManager *files = [NSFileManager defaultManager];
    NSMutableArray *results = [NSMutableArray array];
    NSArray *names = [[files contentsOfDirectoryAtPath:folder error:NULL]
        sortedArrayUsingSelector:@selector(compare:)];
    for (NSString *name in names) {
        NSString *extension = [name.pathExtension lowercaseString];
        NSString *path = [folder stringByAppendingPathComponent:name];
        BOOL isDirectory = NO;
        if ((![extension isEqualToString:@"epub"] && ![extension isEqualToString:@"pdf"]) ||
            ![files fileExistsAtPath:path isDirectory:&isDirectory] || isDirectory)
            continue;
        BOOL isNew = NO;
        NSError *error = nil;
        RDBook *book = [library importBookAtPath:path isNew:&isNew error:&error];
        if (book)
            [files removeItemAtPath:path error:NULL];
        [results addObject:[[RDInboxResult alloc] initWithFileName:name
                                                              book:book
                                                             isNew:isNew
                                                             error:book ? nil : error]];
    }
    return results;
}

@end
