#import "RDAnnotationStore.h"

NSString *const RDAnnotationErrorDomain = @"RDAnnotationErrorDomain";
const NSUInteger RDHighlightColorCount = 5;

static const NSInteger kFormatVersion = 1;

static NSError *StoreError(RDAnnotationError code, NSString *message) {
    return [NSError errorWithDomain:RDAnnotationErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey : message}];
}

static NSNumber *Count(NSUInteger value) {
    return [NSNumber numberWithUnsignedInteger:value];
}

static BOOL ReadCount(NSDictionary *dictionary, NSString *key, NSUInteger *value) {
    id number = [dictionary objectForKey:key];
    if (![number isKindOfClass:[NSNumber class]])
        return NO;
    double raw = [number doubleValue];
    if (raw < 0 || raw != floor(raw) || raw > 4294967295.0)
        return NO;
    *value = (NSUInteger)raw;
    return YES;
}

static NSString *ReadString(NSDictionary *dictionary, NSString *key) {
    id string = [dictionary objectForKey:key];
    return [string isKindOfClass:[NSString class]] ? string : nil;
}

@implementation RDHighlight

@synthesize identifier = _identifier;
@synthesize spineIndex = _spineIndex;
@synthesize start = _start;
@synthesize end = _end;
@synthesize quote = _quote;
@synthesize colorIndex = _colorIndex;
@synthesize note = _note;
@synthesize created = _created;

- (instancetype)initWithIdentifier:(NSString *)identifier
                        spineIndex:(NSUInteger)spineIndex
                             start:(NSUInteger)start
                               end:(NSUInteger)end
                             quote:(NSString *)quote
                        colorIndex:(NSUInteger)colorIndex
                              note:(NSString *)note
                           created:(NSTimeInterval)created {
    if ((self = [super init])) {
        _identifier = [identifier copy];
        _spineIndex = spineIndex;
        _start = start;
        _end = end;
        _quote = [quote copy];
        _colorIndex = colorIndex;
        _note = note.length ? [note copy] : nil;
        _created = created;
    }
    return self;
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *form = [NSMutableDictionary
        dictionaryWithObjectsAndKeys:_identifier, @"id", Count(_spineIndex), @"spine",
                                     Count(_start), @"start", Count(_end), @"end", _quote, @"quote",
                                     Count(_colorIndex), @"color",
                                     [NSNumber numberWithDouble:_created], @"created", nil];
    if (_note)
        [form setObject:_note forKey:@"note"];
    return form;
}

+ (RDHighlight *)highlightFromDictionary:(NSDictionary *)form {
    if (![form isKindOfClass:[NSDictionary class]])
        return nil;
    NSUInteger spine, start, end, color;
    NSString *identifier = ReadString(form, @"id"), *quote = ReadString(form, @"quote");
    id created = [form objectForKey:@"created"];
    if (!identifier.length || !quote || ![created isKindOfClass:[NSNumber class]])
        return nil;
    if (!ReadCount(form, @"spine", &spine) || !ReadCount(form, @"start", &start) ||
        !ReadCount(form, @"end", &end) || !ReadCount(form, @"color", &color))
        return nil;
    if (end <= start || color >= RDHighlightColorCount)
        return nil;
    id note = [form objectForKey:@"note"];
    if (note && ![note isKindOfClass:[NSString class]])
        return nil;
    return [[RDHighlight alloc] initWithIdentifier:identifier
                                        spineIndex:spine
                                             start:start
                                               end:end
                                             quote:quote
                                        colorIndex:color
                                              note:note
                                           created:[created doubleValue]];
}

@end

static NSComparisonResult CompareHighlights(RDHighlight *a, RDHighlight *b, void *context) {
    if (a.spineIndex != b.spineIndex)
        return a.spineIndex < b.spineIndex ? NSOrderedAscending : NSOrderedDescending;
    if (a.start != b.start)
        return a.start < b.start ? NSOrderedAscending : NSOrderedDescending;
    if (a.end != b.end)
        return a.end < b.end ? NSOrderedAscending : NSOrderedDescending;
    if (a.created != b.created)
        return a.created < b.created ? NSOrderedAscending : NSOrderedDescending;
    return [a.identifier compare:b.identifier];
}

@implementation RDAnnotationStore

@synthesize bookmarks = _bookmarks;
@synthesize pins = _pins;
@synthesize position = _position;

+ (instancetype)emptyStore {
    RDAnnotationStore *store = [[RDAnnotationStore alloc] init];
    store->_highlights = [[NSMutableArray alloc] init];
    store->_bookmarks = [[NSArray alloc] init];
    store->_pins = [[NSArray alloc] init];
    return store;
}

+ (RDAnnotationStore *)storeFromDictionary:(NSDictionary *)dictionary error:(NSError **)error {
    id version = [dictionary isKindOfClass:[NSDictionary class]]
                     ? [dictionary objectForKey:@"version"]
                     : nil;
    if (![version isKindOfClass:[NSNumber class]]) {
        if (error)
            *error = StoreError(RDAnnotationErrorCorrupt, @"Not an annotations file");
        return nil;
    }
    if ([version integerValue] > kFormatVersion) {
        if (error)
            *error = StoreError(RDAnnotationErrorUnsupportedVersion,
                                @"Written by a newer version of the app");
        return nil;
    }
    RDAnnotationStore *store = [self emptyStore];
    id highlights = [dictionary objectForKey:@"highlights"];
    if (highlights && ![highlights isKindOfClass:[NSArray class]])
        highlights = nil;
    for (id form in highlights) {
        RDHighlight *highlight = [RDHighlight highlightFromDictionary:form];
        if (!highlight) {
            if (error)
                *error = StoreError(RDAnnotationErrorCorrupt, @"A highlight is malformed");
            return nil;
        }
        [store->_highlights addObject:highlight];
    }
    [store->_highlights sortUsingFunction:CompareHighlights context:NULL];
    return store;
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableArray *highlights = [NSMutableArray array];
    for (RDHighlight *highlight in _highlights)
        [highlights addObject:[highlight dictionaryRepresentation]];
    return [NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithInteger:kFormatVersion],
                                                      @"version", highlights, @"highlights", nil];
}

- (NSArray *)highlights {
    return [_highlights copy];
}

- (RDHighlight *)addHighlightInSpine:(NSUInteger)spineIndex
                               start:(NSUInteger)start
                                 end:(NSUInteger)end
                               quote:(NSString *)quote
                          colorIndex:(NSUInteger)colorIndex {
    if (end <= start || colorIndex >= RDHighlightColorCount)
        return nil;
    RDHighlight *highlight =
        [[RDHighlight alloc] initWithIdentifier:[[NSProcessInfo processInfo] globallyUniqueString]
                                     spineIndex:spineIndex
                                          start:start
                                            end:end
                                          quote:quote
                                     colorIndex:colorIndex
                                           note:nil
                                        created:[[NSDate date] timeIntervalSince1970]];
    [_highlights addObject:highlight];
    [_highlights sortUsingFunction:CompareHighlights context:NULL];
    return highlight;
}

- (BOOL)removeHighlightWithIdentifier:(NSString *)identifier {
    for (RDHighlight *highlight in _highlights) {
        if ([highlight.identifier isEqualToString:identifier]) {
            [_highlights removeObject:highlight];
            return YES;
        }
    }
    return NO;
}

- (NSArray *)highlightsInSpine:(NSUInteger)spineIndex {
    NSMutableArray *found = [NSMutableArray array];
    for (RDHighlight *highlight in _highlights) {
        if (highlight.spineIndex == spineIndex)
            [found addObject:highlight];
    }
    return found;
}

@end
