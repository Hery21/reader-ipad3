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

NSString *RDEPUBResolvePath(NSString *basePath, NSString *href) {
    NSString *reference = href;
    for (NSString *separator in @[ @"#", @"?" ]) {
        NSRange range = [reference rangeOfString:separator];
        if (range.location != NSNotFound)
            reference = [reference substringToIndex:range.location];
    }
    if (!reference.length)
        return nil;
    NSRange colon = [reference rangeOfString:@":"];
    NSRange slash = [reference rangeOfString:@"/"];
    if (colon.location != NSNotFound &&
        (slash.location == NSNotFound || colon.location < slash.location))
        return nil; // a URL scheme
    NSString *decoded = [reference stringByRemovingPercentEncoding];
    if (!decoded)
        return nil;

    NSMutableArray *parts = [NSMutableArray array];
    if (![decoded hasPrefix:@"/"]) {
        for (NSString *part in
             [[basePath stringByDeletingLastPathComponent] componentsSeparatedByString:@"/"]) {
            if (part.length)
                [parts addObject:part];
        }
    }
    for (NSString *part in [decoded componentsSeparatedByString:@"/"]) {
        if (!part.length || [part isEqualToString:@"."])
            continue;
        if ([part isEqualToString:@".."]) {
            if (!parts.count)
                return nil;
            [parts removeLastObject];
        } else {
            [parts addObject:part];
        }
    }
    return parts.count ? [parts componentsJoinedByString:@"/"] : nil;
}

NSString *RDEPUBFragmentOfHref(NSString *href) {
    NSRange hash = [href rangeOfString:@"#"];
    if (hash.location == NSNotFound)
        return nil;
    NSString *fragment =
        [[href substringFromIndex:hash.location + 1] stringByRemovingPercentEncoding];
    return fragment.length ? fragment : nil;
}

@implementation RDEPUBItem

@synthesize identifier = _identifier;
@synthesize path = _path;
@synthesize mediaType = _mediaType;
@synthesize properties = _properties;
@synthesize linear = _linear;

- (instancetype)initWithIdentifier:(NSString *)identifier
                              path:(NSString *)path
                         mediaType:(NSString *)mediaType
                        properties:(NSArray *)properties
                            linear:(BOOL)linear {
    if ((self = [super init])) {
        _identifier = [identifier copy];
        _path = [path copy];
        _mediaType = [mediaType copy];
        _properties = [properties copy];
        _linear = linear;
    }
    return self;
}

@end

@implementation RDEPUBPackage

@synthesize title = _title;
@synthesize author = _author;
@synthesize language = _language;
@synthesize identifier = _identifier;
@synthesize packagePath = _packagePath;
@synthesize manifest = _manifest;
@synthesize spine = _spine;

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

    NSMutableArray *manifest = [NSMutableArray array];
    NSMutableDictionary *byIdentifier = [NSMutableDictionary dictionary];
    NSMutableDictionary *byPath = [NSMutableDictionary dictionary];
    for (RDXMLElement *element in [[package firstChildNamed:@"manifest"] childrenNamed:@"item"]) {
        NSString *identifier = [element attribute:@"id"];
        NSString *itemPath = RDEPUBResolvePath(_packagePath, [element attribute:@"href"] ?: @"");
        if (!identifier || !itemPath || ![archive hasEntry:itemPath])
            continue;
        NSMutableArray *properties = [NSMutableArray array];
        for (NSString *property in [[element attribute:@"properties"]
                 componentsSeparatedByCharactersInSet:[NSCharacterSet
                                                          whitespaceAndNewlineCharacterSet]]) {
            if (property.length)
                [properties addObject:property];
        }
        RDEPUBItem *item =
            [[RDEPUBItem alloc] initWithIdentifier:identifier
                                              path:itemPath
                                         mediaType:[element attribute:@"media-type"] ?: @""
                                        properties:properties
                                            linear:YES];
        [manifest addObject:item];
        [byIdentifier setObject:item forKey:identifier];
        [byPath setObject:item forKey:itemPath];
    }
    NSMutableArray *spine = [NSMutableArray array];
    for (RDXMLElement *reference in [[package firstChildNamed:@"spine"] childrenNamed:@"itemref"]) {
        RDEPUBItem *item = [byIdentifier objectForKey:[reference attribute:@"idref"] ?: @""];
        if (!item)
            continue;
        BOOL linear = ![[[reference attribute:@"linear"] lowercaseString] isEqualToString:@"no"];
        [spine addObject:[[RDEPUBItem alloc] initWithIdentifier:item.identifier
                                                           path:item.path
                                                      mediaType:item.mediaType
                                                     properties:item.properties
                                                         linear:linear]];
    }
    if (!spine.count) {
        *error = EPUBError(RDEPUBErrorInvalidPackage, @"The book has nothing to read");
        return NO;
    }
    _manifest = [manifest copy];
    _spine = [spine copy];
    _itemsByPath = [byPath copy];
    return YES;
}

- (RDEPUBItem *)itemForPath:(NSString *)path {
    return [_itemsByPath objectForKey:path];
}

@end
