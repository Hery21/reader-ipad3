#import "RDXMLElement.h"

static NSString *LocalName(NSString *qualified) {
    NSRange colon = [qualified rangeOfString:@":" options:NSBackwardsSearch];
    return colon.location == NSNotFound ? qualified
                                        : [qualified substringFromIndex:colon.location + 1];
}

@interface RDXMLElement ()
- (instancetype)initWithName:(NSString *)name attributes:(NSDictionary *)attributes;
- (void)addChild:(RDXMLElement *)child;
- (void)appendText:(NSString *)text;
@end

@interface RDXMLBuilder : NSObject <NSXMLParserDelegate> {
  @private
    NSMutableArray *_stack;
    RDXMLElement *_root;
}
@property (nonatomic, readonly) RDXMLElement *root;
@end

@implementation RDXMLBuilder

@synthesize root = _root;

- (instancetype)init {
    if ((self = [super init]))
        _stack = [[NSMutableArray alloc] init];
    return self;
}

- (void)parser:(NSXMLParser *)parser
    didStartElement:(NSString *)elementName
       namespaceURI:(NSString *)namespaceURI
      qualifiedName:(NSString *)qName
         attributes:(NSDictionary *)attributes {
    NSMutableDictionary *local = [NSMutableDictionary dictionary];
    for (NSString *key in attributes) {
        if ([key isEqualToString:@"xmlns"] || [key hasPrefix:@"xmlns:"])
            continue;
        [local setObject:[attributes objectForKey:key] forKey:LocalName(key)];
    }
    RDXMLElement *element = [[RDXMLElement alloc] initWithName:LocalName(elementName)
                                                    attributes:local];
    if (_stack.count)
        [(RDXMLElement *)_stack.lastObject addChild:element];
    else
        _root = element;
    [_stack addObject:element];
}

- (void)parser:(NSXMLParser *)parser
    didEndElement:(NSString *)elementName
     namespaceURI:(NSString *)namespaceURI
    qualifiedName:(NSString *)qName {
    [_stack removeLastObject];
}

- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)string {
    if (_stack.count)
        [(RDXMLElement *)_stack.lastObject appendText:string];
}

- (void)parser:(NSXMLParser *)parser foundCDATA:(NSData *)data {
    NSString *string = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (string && _stack.count)
        [(RDXMLElement *)_stack.lastObject appendText:string];
}

@end

// shortcut: only these HTML entities are rewritten to numeric references, and only for UTF-8
// documents (XHTML nav files use them without a DTD the parser can load). Add names as books need.
static NSDictionary *HTMLEntities(void) {
    return [NSDictionary dictionaryWithObjectsAndKeys:@"160", @"nbsp", @"169", @"copy", @"174",
                                                      @"reg", @"8212", @"mdash", @"8211", @"ndash",
                                                      @"8230", @"hellip", @"8216", @"lsquo",
                                                      @"8217", @"rsquo", @"8220", @"ldquo", @"8221",
                                                      @"rdquo", @"171", @"laquo", @"187", @"raquo",
                                                      @"183", @"middot", @"8226", @"bull", @"8482",
                                                      @"trade", @"176", @"deg", nil];
}

static NSData *WithNumericEntities(NSData *data) {
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!text || [text rangeOfString:@"&"].location == NSNotFound)
        return data;
    NSRange declared = [text rangeOfString:@"encoding="
                                   options:NSCaseInsensitiveSearch
                                     range:NSMakeRange(0, MIN((NSUInteger)200, text.length))];
    if (declared.location != NSNotFound &&
        [text rangeOfString:@"utf-8"
                    options:NSCaseInsensitiveSearch
                      range:NSMakeRange(declared.location,
                                        MIN((NSUInteger)20, text.length - declared.location))]
                .location == NSNotFound)
        return data;
    NSDictionary *entities = HTMLEntities();
    for (NSString *name in entities) {
        NSString *reference = [NSString stringWithFormat:@"&%@;", name];
        if ([text rangeOfString:reference].location == NSNotFound)
            continue;
        text = [text
            stringByReplacingOccurrencesOfString:reference
                                      withString:[NSString
                                                     stringWithFormat:@"&#%@;",
                                                                      [entities
                                                                          objectForKey:name]]];
    }
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

@implementation RDXMLElement

@synthesize name = _name;
@synthesize attributes = _attributes;

+ (RDXMLElement *)parseData:(NSData *)data error:(NSError **)error {
    RDXMLBuilder *builder = [[RDXMLBuilder alloc] init];
    NSXMLParser *parser = [[NSXMLParser alloc] initWithData:WithNumericEntities(data)];
    parser.delegate = builder;
    parser.shouldProcessNamespaces = NO;
    parser.shouldResolveExternalEntities = NO;
    BOOL ok = data.length > 0 && [parser parse] && builder.root != nil;
    if (!ok) {
        if (error)
            *error = parser.parserError
                         ?: [NSError errorWithDomain:NSXMLParserErrorDomain
                                                code:NSXMLParserPrematureDocumentEndError
                                            userInfo:nil];
        return nil;
    }
    return builder.root;
}

- (instancetype)initWithName:(NSString *)name attributes:(NSDictionary *)attributes {
    if ((self = [super init])) {
        _name = [name copy];
        _attributes = [attributes copy];
        _content = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)addChild:(RDXMLElement *)child {
    [_content addObject:child];
}

- (void)appendText:(NSString *)text {
    id last = _content.lastObject;
    if ([last isKindOfClass:[NSString class]])
        [_content replaceObjectAtIndex:_content.count - 1
                            withObject:[last stringByAppendingString:text]];
    else
        [_content addObject:text];
}

- (NSArray *)content {
    return [NSArray arrayWithArray:_content];
}

- (NSArray *)children {
    NSMutableArray *children = [NSMutableArray array];
    for (id item in _content)
        if ([item isKindOfClass:[RDXMLElement class]])
            [children addObject:item];
    return children;
}

- (NSString *)text {
    NSMutableString *text = [NSMutableString string];
    for (id item in _content)
        if ([item isKindOfClass:[NSString class]])
            [text appendString:item];
    return text;
}

- (NSString *)allText {
    NSMutableString *text = [NSMutableString string];
    for (id item in _content)
        [text appendString:[item isKindOfClass:[NSString class]] ? item
                                                                 : [(RDXMLElement *)item allText]];
    return text;
}

- (NSString *)attribute:(NSString *)name {
    return [_attributes objectForKey:name];
}

- (RDXMLElement *)firstChildNamed:(NSString *)name {
    return [[self childrenNamed:name] firstObject];
}

- (NSArray *)childrenNamed:(NSString *)name {
    NSMutableArray *found = [NSMutableArray array];
    for (RDXMLElement *child in self.children)
        if ([child.name isEqualToString:name])
            [found addObject:child];
    return found;
}

- (NSArray *)descendantsNamed:(NSString *)name {
    NSMutableArray *found = [NSMutableArray array];
    for (RDXMLElement *child in self.children) {
        if ([child.name isEqualToString:name])
            [found addObject:child];
        [found addObjectsFromArray:[child descendantsNamed:name]];
    }
    return found;
}

@end
