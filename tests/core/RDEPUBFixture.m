#import "RDEPUBFixture.h"
#import "RDZipBuilder.h"

@implementation RDEPUBFixture

+ (NSString *)containerPointingAt:(NSString *)opfPath {
    return [NSString
        stringWithFormat:@"<?xml version=\"1.0\"?><container version=\"1.0\" "
                         @"xmlns=\"urn:oasis:names:tc:opendocument:xmlns:container\">"
                         @"<rootfiles><rootfile full-path=\"%@\" "
                         @"media-type=\"application/oebps-package+xml\"/></rootfiles></container>",
                         opfPath];
}

+ (NSString *)opfWithMetadata:(NSString *)metadata
                     manifest:(NSString *)manifest
                        spine:(NSString *)spine {
    return [NSString
        stringWithFormat:@"<?xml version=\"1.0\"?><package xmlns=\"http://www.idpf.org/2007/opf\" "
                         @"version=\"3.0\" unique-identifier=\"id\">"
                         @"<metadata xmlns:dc=\"http://purl.org/dc/elements/1.1/\" "
                         @"xmlns:opf=\"http://www.idpf.org/2007/opf\">%@</metadata>"
                         @"<manifest>%@</manifest><spine>%@</spine></package>",
                         metadata, manifest, spine];
}

+ (RDZipArchive *)archiveWithOPF:(NSString *)opf
                          atPath:(NSString *)opfPath
                           files:(NSDictionary *)files {
    NSMutableArray *entries = [NSMutableArray array];
    [entries addObject:@{
        @"name" : @"mimetype",
        @"data" : [@"application/epub+zip" dataUsingEncoding:NSUTF8StringEncoding]
    }];
    [entries addObject:@{
        @"name" : @"META-INF/container.xml",
        @"data" : [[self containerPointingAt:opfPath] dataUsingEncoding:NSUTF8StringEncoding]
    }];
    [entries
        addObject:@{@"name" : opfPath, @"data" : [opf dataUsingEncoding:NSUTF8StringEncoding]}];
    for (NSString *path in files) {
        [entries addObject:@{
            @"name" : path,
            @"data" : [[files objectForKey:path] dataUsingEncoding:NSUTF8StringEncoding]
        }];
    }
    return [RDZipArchive archiveWithData:[RDZipBuilder zipWithEntries:entries comment:nil]
                                   error:NULL];
}

@end
