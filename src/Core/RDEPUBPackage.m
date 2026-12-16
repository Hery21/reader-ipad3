#import "RDEPUBPackage.h"
#import "RDXMLElement.h"

NSString *const RDEPUBErrorDomain = @"RDEPUBErrorDomain";

static NSError *EPUBError(RDEPUBError code, NSString *message) {
    return [NSError errorWithDomain:RDEPUBErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey : message}];
}

static NSString *Trimmed(NSString *string) {
    NSString *trimmed =
        [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return trimmed.length ? trimmed : nil;
}

@implementation RDEPUBPackage

@synthesize title = _title;
@synthesize author = _author;
@synthesize language = _language;
@synthesize identifier = _identifier;
@synthesize packagePath = _packagePath;

+ (RDEPUBPackage *)packageWithArchive:(RDZipArchive *)archive error:(NSError **)error {
    NSError *failure = nil;
    RDEPUBPackage *package = [[RDEPUBPackage alloc] init];
    if (![package loadFromArchive:archive error:&failure]) {
        if (error)
            *error = failure;
        return nil;
    }
    return package;
}

- (BOOL)loadFromArchive:(RDZipArchive *)archive error:(NSError **)error {
    NSData *containerData = [archive dataForEntry:@"META-INF/container.xml" error:NULL];
    if (!containerData) {
        *error = EPUBError(RDEPUBErrorNotAnEPUB, @"No META-INF/container.xml");
        return NO;
    }
    RDXMLElement *container = [RDXMLElement parseData:containerData error:NULL];
    NSString *path = nil;
    for (RDXMLElement *rootfile in [container descendantsNamed:@"rootfile"]) {
        NSString *type = [rootfile attribute:@"media-type"];
        if (!type || [type isEqualToString:@"application/oebps-package+xml"]) {
            path = [rootfile attribute:@"full-path"];
            break;
        }
    }
    if (!path.length) {
        *error = EPUBError(RDEPUBErrorNotAnEPUB, @"The container names no package file");
        return NO;
    }
    NSData *packageData = [archive dataForEntry:path error:NULL];
    if (!packageData) {
        *error = EPUBError(RDEPUBErrorMissingPackage,
                           [NSString stringWithFormat:@"Package file %@ is missing", path]);
        return NO;
    }
    RDXMLElement *package = [RDXMLElement parseData:packageData error:NULL];
    if (!package || ![package.name isEqualToString:@"package"]) {
        *error = EPUBError(RDEPUBErrorInvalidPackage, @"The package file is not readable");
        return NO;
    }
    _packagePath = [path copy];
    RDXMLElement *metadata = [package firstChildNamed:@"metadata"];
    _title = [Trimmed([[metadata firstChildNamed:@"title"] allText]) copy];
    _language = [Trimmed([[metadata firstChildNamed:@"language"] allText]) copy];
    _identifier = [Trimmed([[metadata firstChildNamed:@"identifier"] allText]) copy];
    NSMutableArray *authors = [NSMutableArray array];
    for (RDXMLElement *creator in [metadata childrenNamed:@"creator"]) {
        NSString *name = Trimmed(creator.allText);
        if (name)
            [authors addObject:name];
    }
    _author = authors.count ? [[authors componentsJoinedByString:@", "] copy] : nil;
    return YES;
}

@end
