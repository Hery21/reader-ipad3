#import "RDAnnotationStore.h"
#import "RDJSONFile.h"
#import "RDJSONValues.h"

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

/// The string, or nil if it is nil, empty or only whitespace.
static NSString *NilIfBlank(NSString *string) {
    return
        [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
                .length
            ? string
            : nil;
}

static NSString *NewIdentifier(void) {
    return [[NSProcessInfo processInfo] globallyUniqueString];
}
static NSTimeInterval Now(void) {
    return [[NSDate date] timeIntervalSince1970];
}

static NSComparisonResult Compare(double a, double b) {
    return a < b ? NSOrderedAscending : (a > b ? NSOrderedDescending : NSOrderedSame);
}

// ---- highlights ----

@interface RDHighlight ()
- (instancetype)initWithIdentifier:(NSString *)identifier
                        spineIndex:(NSUInteger)spineIndex
                             start:(NSUInteger)start
                               end:(NSUInteger)end
                             quote:(NSString *)quote
                        colorIndex:(NSUInteger)colorIndex
                              note:(nullable NSString *)note
                           created:(NSTimeInterval)created;
+ (nullable RDHighlight *)highlightFromDictionary:(NSDictionary *)form;
- (NSDictionary *)dictionaryRepresentation;
- (RDHighlight *)highlightWithColorIndex:(NSUInteger)colorIndex;
- (RDHighlight *)highlightWithNote:(nullable NSString *)note;
@end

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
        _note = [NilIfBlank(note) copy];
        _created = created;
    }
    return self;
}

- (RDHighlight *)highlightWithColorIndex:(NSUInteger)colorIndex {
    return [[RDHighlight alloc] initWithIdentifier:_identifier
                                        spineIndex:_spineIndex
                                             start:_start
                                               end:_end
                                             quote:_quote
                                        colorIndex:colorIndex
                                              note:_note
                                           created:_created];
}

- (RDHighlight *)highlightWithNote:(NSString *)note {
    return [[RDHighlight alloc] initWithIdentifier:_identifier
                                        spineIndex:_spineIndex
                                             start:_start
                                               end:_end
                                             quote:_quote
                                        colorIndex:_colorIndex
                                              note:note
                                           created:_created];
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
    NSString *identifier = RDJSONReadString(form, @"id"), *quote = RDJSONReadString(form, @"quote");
    id created = [form objectForKey:@"created"];
    if (!identifier.length || !quote || ![created isKindOfClass:[NSNumber class]])
        return nil;
    if (!RDJSONReadCount(form, @"spine", &spine) || !RDJSONReadCount(form, @"start", &start) ||
        !RDJSONReadCount(form, @"end", &end) || !RDJSONReadCount(form, @"color", &color))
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
    NSComparisonResult order = Compare(a.spineIndex, b.spineIndex);
    if (order == NSOrderedSame)
        order = Compare(a.start, b.start);
    if (order == NSOrderedSame)
        order = Compare(a.end, b.end);
    if (order == NSOrderedSame)
        order = Compare(a.created, b.created);
    return order == NSOrderedSame ? [a.identifier compare:b.identifier] : order;
}

// ---- bookmarks ----

@interface RDBookmark ()
- (instancetype)initWithIdentifier:(NSString *)identifier
                          location:(RDLocation *)location
                             label:(nullable NSString *)label
                           created:(NSTimeInterval)created;
+ (nullable RDBookmark *)bookmarkFromDictionary:(NSDictionary *)form;
- (NSDictionary *)dictionaryRepresentation;
- (RDBookmark *)bookmarkWithLabel:(nullable NSString *)label;
@end

@implementation RDBookmark

@synthesize identifier = _identifier;
@synthesize location = _location;
@synthesize label = _label;
@synthesize created = _created;

- (instancetype)initWithIdentifier:(NSString *)identifier
                          location:(RDLocation *)location
                             label:(NSString *)label
                           created:(NSTimeInterval)created {
    if ((self = [super init])) {
        _identifier = [identifier copy];
        _location = location;
        _label = [NilIfBlank(label) copy];
        _created = created;
    }
    return self;
}

- (RDBookmark *)bookmarkWithLabel:(NSString *)label {
    return [[RDBookmark alloc] initWithIdentifier:_identifier
                                         location:_location
                                            label:label
                                          created:_created];
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *form = [NSMutableDictionary
        dictionaryWithObjectsAndKeys:_identifier, @"id", [_location dictionaryRepresentation],
                                     @"location", [NSNumber numberWithDouble:_created], @"created",
                                     nil];
    if (_label)
        [form setObject:_label forKey:@"label"];
    return form;
}

+ (RDBookmark *)bookmarkFromDictionary:(NSDictionary *)form {
    if (![form isKindOfClass:[NSDictionary class]])
        return nil;
    NSString *identifier = RDJSONReadString(form, @"id");
    RDLocation *location = [RDLocation locationFromDictionary:[form objectForKey:@"location"]];
    id created = [form objectForKey:@"created"], label = [form objectForKey:@"label"];
    if (!identifier.length || !location || ![created isKindOfClass:[NSNumber class]])
        return nil;
    if (label && ![label isKindOfClass:[NSString class]])
        return nil;
    return [[RDBookmark alloc] initWithIdentifier:identifier
                                         location:location
                                            label:label
                                          created:[created doubleValue]];
}

@end

static NSComparisonResult CompareBookmarks(RDBookmark *a, RDBookmark *b, void *context) {
    NSComparisonResult order = Compare(a.location.spineIndex, b.location.spineIndex);
    if (order == NSOrderedSame)
        order = Compare(a.location.offset, b.location.offset);
    if (order == NSOrderedSame)
        order = Compare(a.created, b.created);
    return order == NSOrderedSame ? [a.identifier compare:b.identifier] : order;
}

// ---- pins ----

@interface RDPin ()
- (instancetype)initWithIdentifier:(NSString *)identifier
                              page:(NSUInteger)page
                                 x:(double)x
                                 y:(double)y
                              text:(NSString *)text
                           created:(NSTimeInterval)created;
+ (nullable RDPin *)pinFromDictionary:(NSDictionary *)form;
- (NSDictionary *)dictionaryRepresentation;
- (RDPin *)pinWithText:(NSString *)text;
@end

static BOOL IsOnPage(double coordinate) {
    return coordinate >= 0 && coordinate <= 1;
} // false for NaN

@implementation RDPin

@synthesize identifier = _identifier;
@synthesize page = _page;
@synthesize x = _x;
@synthesize y = _y;
@synthesize text = _text;
@synthesize created = _created;

- (instancetype)initWithIdentifier:(NSString *)identifier
                              page:(NSUInteger)page
                                 x:(double)x
                                 y:(double)y
                              text:(NSString *)text
                           created:(NSTimeInterval)created {
    if ((self = [super init])) {
        _identifier = [identifier copy];
        _page = page;
        _x = x;
        _y = y;
        _text = [text copy];
        _created = created;
    }
    return self;
}

- (RDPin *)pinWithText:(NSString *)text {
    return [[RDPin alloc] initWithIdentifier:_identifier
                                        page:_page
                                           x:_x
                                           y:_y
                                        text:text
                                     created:_created];
}

- (NSDictionary *)dictionaryRepresentation {
    return [NSDictionary dictionaryWithObjectsAndKeys:_identifier, @"id", Count(_page), @"page",
                                                      [NSNumber numberWithDouble:_x], @"x",
                                                      [NSNumber numberWithDouble:_y], @"y", _text,
                                                      @"text", [NSNumber numberWithDouble:_created],
                                                      @"created", nil];
}

+ (RDPin *)pinFromDictionary:(NSDictionary *)form {
    if (![form isKindOfClass:[NSDictionary class]])
        return nil;
    NSUInteger page;
    NSString *identifier = RDJSONReadString(form, @"id"), *text = RDJSONReadString(form, @"text");
    id x = [form objectForKey:@"x"], y = [form objectForKey:@"y"],
       created = [form objectForKey:@"created"];
    if (!identifier.length || !text || !RDJSONReadCount(form, @"page", &page))
        return nil;
    if (![x isKindOfClass:[NSNumber class]] || ![y isKindOfClass:[NSNumber class]] ||
        ![created isKindOfClass:[NSNumber class]])
        return nil;
    if (!IsOnPage([x doubleValue]) || !IsOnPage([y doubleValue]))
        return nil;
    return [[RDPin alloc] initWithIdentifier:identifier
                                        page:page
                                           x:[x doubleValue]
                                           y:[y doubleValue]
                                        text:text
                                     created:[created doubleValue]];
}

@end

static NSComparisonResult ComparePins(RDPin *a, RDPin *b, void *context) {
    NSComparisonResult order = Compare(a.page, b.page);
    if (order == NSOrderedSame)
        order = Compare(a.y, b.y);
    if (order == NSOrderedSame)
        order = Compare(a.x, b.x);
    if (order == NSOrderedSame)
        order = Compare(a.created, b.created);
    return order == NSOrderedSame ? [a.identifier compare:b.identifier] : order;
}

// ---- the store ----

@implementation RDAnnotationStore

@synthesize position = _position;
@synthesize path = _path;
@synthesize wasRecovered = _wasRecovered;

+ (instancetype)emptyStore {
    RDAnnotationStore *store = [[RDAnnotationStore alloc] init];
    store->_highlights = [[NSMutableArray alloc] init];
    store->_bookmarks = [[NSMutableArray alloc] init];
    store->_pins = [[NSMutableArray alloc] init];
    return store;
}

typedef id (*RecordParser)(NSDictionary *form);

static id ParseHighlight(NSDictionary *form) {
    return [RDHighlight highlightFromDictionary:form];
}
static id ParseBookmark(NSDictionary *form) {
    return [RDBookmark bookmarkFromDictionary:form];
}
static id ParsePin(NSDictionary *form) {
    return [RDPin pinFromDictionary:form];
}

/// Reads an optional array of records into `target`, failing the whole load if any record is
/// malformed.
static BOOL LoadRecords(NSDictionary *dictionary, NSString *key, NSMutableArray *target,
                        RecordParser parse) {
    id records = [dictionary objectForKey:key];
    if (!records)
        return YES;
    if (![records isKindOfClass:[NSArray class]])
        return NO;
    for (id form in records) {
        id record = parse(form);
        if (!record)
            return NO;
        [target addObject:record];
    }
    return YES;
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
    id savedPosition = [dictionary objectForKey:@"position"];
    BOOL ok = LoadRecords(dictionary, @"highlights", store->_highlights, ParseHighlight) &&
              LoadRecords(dictionary, @"bookmarks", store->_bookmarks, ParseBookmark) &&
              LoadRecords(dictionary, @"pins", store->_pins, ParsePin);
    if (ok && savedPosition) {
        store->_position = [RDLocation locationFromDictionary:savedPosition];
        ok = store->_position != nil;
    }
    if (!ok) {
        if (error)
            *error = StoreError(RDAnnotationErrorCorrupt, @"The annotations file is malformed");
        return nil;
    }
    [store->_highlights sortUsingFunction:CompareHighlights context:NULL];
    [store->_bookmarks sortUsingFunction:CompareBookmarks context:NULL];
    [store->_pins sortUsingFunction:ComparePins context:NULL];
    return store;
}

+ (RDAnnotationStore *)storeAtPath:(NSString *)path error:(NSError **)error {
    RDJSONFileStatus status;
    id object = [RDJSONFile readPath:path status:&status];
    RDAnnotationStore *store = nil;
    if (status == RDJSONFileMissing) {
        store = [self emptyStore];
    } else if (status == RDJSONFileUnreadable) {
        if (error)
            *error = StoreError(RDAnnotationErrorIO,
                                [NSString stringWithFormat:@"Could not read %@", path]);
        return nil;
    } else {
        NSError *parseError = nil;
        store =
            status == RDJSONFileRead ? [self storeFromDictionary:object error:&parseError] : nil;
        if (!store && parseError.code == RDAnnotationErrorUnsupportedVersion) {
            if (error)
                *error = parseError;
            return nil;
        }
        if (!store) {
            // Never overwrite what we could not read: set it aside first.
            if (![RDJSONFile setAsideFileAtPath:path]) {
                if (error)
                    *error = StoreError(
                        RDAnnotationErrorIO,
                        [NSString
                            stringWithFormat:@"Could not set aside the unreadable file %@", path]);
                return nil;
            }
            store = [self emptyStore];
            store->_wasRecovered = YES;
        }
    }
    store->_path = [path copy];
    store->_savedForm = [[store dictionaryRepresentation] copy];
    return store;
}

- (BOOL)hasUnsavedChanges {
    return _savedForm != nil && ![_savedForm isEqualToDictionary:[self dictionaryRepresentation]];
}

- (BOOL)save:(NSError **)error {
    if (!_path) {
        if (error)
            *error = StoreError(RDAnnotationErrorIO, @"This store has no file to save to");
        return NO;
    }
    if (!self.hasUnsavedChanges)
        return YES;
    NSDictionary *form = [self dictionaryRepresentation];
    if (![RDJSONFile writeObject:form toPath:_path]) {
        if (error)
            *error = StoreError(RDAnnotationErrorIO,
                                [NSString stringWithFormat:@"Could not write %@", _path]);
        return NO;
    }
    _savedForm = [form copy];
    return YES;
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableArray *highlights = [NSMutableArray array], *bookmarks = [NSMutableArray array],
                   *pins = [NSMutableArray array];
    for (RDHighlight *highlight in _highlights)
        [highlights addObject:[highlight dictionaryRepresentation]];
    for (RDBookmark *bookmark in _bookmarks)
        [bookmarks addObject:[bookmark dictionaryRepresentation]];
    for (RDPin *pin in _pins)
        [pins addObject:[pin dictionaryRepresentation]];
    NSMutableDictionary *form = [NSMutableDictionary
        dictionaryWithObjectsAndKeys:[NSNumber numberWithInteger:kFormatVersion], @"version",
                                     highlights, @"highlights", bookmarks, @"bookmarks", pins,
                                     @"pins", nil];
    if (_position)
        [form setObject:[_position dictionaryRepresentation] forKey:@"position"];
    return form;
}

- (NSArray *)highlights {
    return [_highlights copy];
}
- (NSArray *)bookmarks {
    return [_bookmarks copy];
}
- (NSArray *)pins {
    return [_pins copy];
}

// highlights

- (RDHighlight *)addHighlightInSpine:(NSUInteger)spineIndex
                               start:(NSUInteger)start
                                 end:(NSUInteger)end
                               quote:(NSString *)quote
                          colorIndex:(NSUInteger)colorIndex {
    if (end <= start || colorIndex >= RDHighlightColorCount)
        return nil;
    RDHighlight *highlight = [[RDHighlight alloc] initWithIdentifier:NewIdentifier()
                                                          spineIndex:spineIndex
                                                               start:start
                                                                 end:end
                                                               quote:quote
                                                          colorIndex:colorIndex
                                                                note:nil
                                                             created:Now()];
    [_highlights addObject:highlight];
    [_highlights sortUsingFunction:CompareHighlights context:NULL];
    return highlight;
}

- (RDHighlight *)highlightWithIdentifier:(NSString *)identifier {
    for (RDHighlight *highlight in _highlights) {
        if ([highlight.identifier isEqualToString:identifier])
            return highlight;
    }
    return nil;
}

- (RDHighlight *)replaceHighlight:(RDHighlight *)old with:(RDHighlight *)replacement {
    [_highlights replaceObjectAtIndex:[_highlights indexOfObjectIdenticalTo:old]
                           withObject:replacement];
    return replacement;
}

- (BOOL)removeHighlightWithIdentifier:(NSString *)identifier {
    RDHighlight *highlight = [self highlightWithIdentifier:identifier];
    if (highlight)
        [_highlights removeObject:highlight];
    return highlight != nil;
}

- (RDHighlight *)setColorIndex:(NSUInteger)colorIndex
    forHighlightWithIdentifier:(NSString *)identifier {
    RDHighlight *highlight = [self highlightWithIdentifier:identifier];
    if (!highlight || colorIndex >= RDHighlightColorCount)
        return nil;
    return [self replaceHighlight:highlight with:[highlight highlightWithColorIndex:colorIndex]];
}

- (RDHighlight *)setNote:(NSString *)note forHighlightWithIdentifier:(NSString *)identifier {
    RDHighlight *highlight = [self highlightWithIdentifier:identifier];
    return highlight ? [self replaceHighlight:highlight with:[highlight highlightWithNote:note]]
                     : nil;
}

- (NSArray *)highlightsInSpine:(NSUInteger)spineIndex {
    NSMutableArray *found = [NSMutableArray array];
    for (RDHighlight *highlight in _highlights) {
        if (highlight.spineIndex == spineIndex)
            [found addObject:highlight];
    }
    return found;
}

// bookmarks

- (RDBookmark *)addBookmarkAtLocation:(RDLocation *)location label:(NSString *)label {
    RDBookmark *bookmark = [[RDBookmark alloc] initWithIdentifier:NewIdentifier()
                                                         location:location
                                                            label:label
                                                          created:Now()];
    [_bookmarks addObject:bookmark];
    [_bookmarks sortUsingFunction:CompareBookmarks context:NULL];
    return bookmark;
}

- (NSArray *)bookmarksInSpine:(NSUInteger)spineIndex from:(NSUInteger)start to:(NSUInteger)end {
    NSMutableArray *found = [NSMutableArray array];
    for (RDBookmark *bookmark in _bookmarks) {
        RDLocation *location = bookmark.location;
        if (location.spineIndex == spineIndex && location.offset >= start && location.offset < end)
            [found addObject:bookmark];
    }
    return found;
}

- (NSArray *)annotationsInReadingOrder {
    // Both lists are already in reading order: merge them.
    NSMutableArray *all = [NSMutableArray array];
    NSUInteger h = 0, b = 0;
    while (h < _highlights.count || b < _bookmarks.count) {
        RDHighlight *highlight = h < _highlights.count ? [_highlights objectAtIndex:h] : nil;
        RDBookmark *bookmark = b < _bookmarks.count ? [_bookmarks objectAtIndex:b] : nil;
        BOOL bookmarkFirst =
            bookmark && (!highlight || bookmark.location.spineIndex < highlight.spineIndex ||
                         (bookmark.location.spineIndex == highlight.spineIndex &&
                          bookmark.location.offset <= highlight.start));
        if (bookmarkFirst) {
            [all addObject:bookmark];
            b++;
        } else {
            [all addObject:highlight];
            h++;
        }
    }
    return all;
}

- (NSArray *)pdfMarksInPageOrder {
    // The three lists are each in order already (highlights by page then position, bookmarks by
    // page, pins by page then top to bottom): merge them, and on one page the bookmark comes first,
    // then the highlights, then the pins.
    NSMutableArray *all = [NSMutableArray array];
    NSUInteger h = 0, b = 0, p = 0;
    while (h < _highlights.count || b < _bookmarks.count || p < _pins.count) {
        RDBookmark *bookmark = b < _bookmarks.count ? [_bookmarks objectAtIndex:b] : nil;
        RDHighlight *highlight = h < _highlights.count ? [_highlights objectAtIndex:h] : nil;
        RDPin *pin = p < _pins.count ? [_pins objectAtIndex:p] : nil;
        NSUInteger bookmarkPage = bookmark ? bookmark.location.spineIndex : NSNotFound;
        NSUInteger highlightPage = highlight ? highlight.spineIndex : NSNotFound;
        NSUInteger pinPage = pin ? pin.page : NSNotFound;
        if (bookmarkPage <= highlightPage && bookmarkPage <= pinPage && b < _bookmarks.count) {
            [all addObject:[_bookmarks objectAtIndex:b++]];
        } else if (highlightPage <= pinPage && h < _highlights.count) {
            [all addObject:[_highlights objectAtIndex:h++]];
        } else {
            [all addObject:[_pins objectAtIndex:p++]];
        }
    }
    return all;
}

- (RDBookmark *)bookmarkWithIdentifier:(NSString *)identifier {
    for (RDBookmark *bookmark in _bookmarks) {
        if ([bookmark.identifier isEqualToString:identifier])
            return bookmark;
    }
    return nil;
}

- (BOOL)removeBookmarkWithIdentifier:(NSString *)identifier {
    RDBookmark *bookmark = [self bookmarkWithIdentifier:identifier];
    if (bookmark)
        [_bookmarks removeObject:bookmark];
    return bookmark != nil;
}

- (RDBookmark *)setLabel:(NSString *)label forBookmarkWithIdentifier:(NSString *)identifier {
    RDBookmark *bookmark = [self bookmarkWithIdentifier:identifier];
    if (!bookmark)
        return nil;
    RDBookmark *replacement = [bookmark bookmarkWithLabel:label];
    [_bookmarks replaceObjectAtIndex:[_bookmarks indexOfObjectIdenticalTo:bookmark]
                          withObject:replacement];
    return replacement;
}

// pins

- (RDPin *)addPinOnPage:(NSUInteger)page x:(double)x y:(double)y text:(NSString *)text {
    if (!IsOnPage(x) || !IsOnPage(y))
        return nil;
    RDPin *pin = [[RDPin alloc] initWithIdentifier:NewIdentifier()
                                              page:page
                                                 x:x
                                                 y:y
                                              text:text
                                           created:Now()];
    [_pins addObject:pin];
    [_pins sortUsingFunction:ComparePins context:NULL];
    return pin;
}

- (RDPin *)pinWithIdentifier:(NSString *)identifier {
    for (RDPin *pin in _pins) {
        if ([pin.identifier isEqualToString:identifier])
            return pin;
    }
    return nil;
}

- (BOOL)removePinWithIdentifier:(NSString *)identifier {
    RDPin *pin = [self pinWithIdentifier:identifier];
    if (pin)
        [_pins removeObject:pin];
    return pin != nil;
}

- (RDPin *)setText:(NSString *)text forPinWithIdentifier:(NSString *)identifier {
    RDPin *pin = [self pinWithIdentifier:identifier];
    if (!pin)
        return nil;
    RDPin *replacement = [pin pinWithText:text];
    [_pins replaceObjectAtIndex:[_pins indexOfObjectIdenticalTo:pin] withObject:replacement];
    return replacement;
}

- (NSArray *)pinsOnPage:(NSUInteger)page {
    NSMutableArray *found = [NSMutableArray array];
    for (RDPin *pin in _pins) {
        if (pin.page == page)
            [found addObject:pin];
    }
    return found;
}

@end
