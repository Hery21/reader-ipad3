#import "RDJSONFile.h"

@implementation RDJSONFile

+ (id)readPath:(NSString *)path status:(RDJSONFileStatus *)status {
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        *status = RDJSONFileMissing;
        return nil;
    }
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) {
        *status = RDJSONFileUnreadable;
        return nil;
    }
    id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    *status = object ? RDJSONFileRead : RDJSONFileNotJSON;
    return object;
}

+ (BOOL)setAsideFileAtPath:(NSString *)path {
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *aside = [path stringByAppendingString:@".bad"];
    if (![files fileExistsAtPath:path])
        return NO;
    [files removeItemAtPath:aside error:NULL];
    return [files moveItemAtPath:path toPath:aside error:NULL];
}

+ (BOOL)writeObject:(id)object toPath:(NSString *)path {
    NSData *data = [NSJSONSerialization dataWithJSONObject:object
                                                   options:NSJSONWritingPrettyPrinted
                                                     error:NULL];
    NSString *folder = [path stringByDeletingLastPathComponent];
    // shortcut: atomicity (temp file, then rename) comes from writeToFile:atomically: and cannot be
    // observed by a host test.
    return data != nil &&
           [[NSFileManager defaultManager] createDirectoryAtPath:folder
                                     withIntermediateDirectories:YES
                                                      attributes:nil
                                                           error:NULL] &&
           [data writeToFile:path atomically:YES];
}

@end
