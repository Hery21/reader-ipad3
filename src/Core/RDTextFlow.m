#import "RDTextFlow.h"
#import "RDXMLElement.h"

typedef struct {
    NSUInteger index;  // first character in the string
    NSUInteger source; // its source offset
    NSUInteger length; // characters mapped one to one from here
} RDTextSegment;

static BOOL IsCollapsible(unichar c) {
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f';
}

static BOOL Same(NSString *a, NSString *b) {
    return a == b || [a isEqualToString:b];
}

@implementation RDTextRun

@synthesize range = _range;
@synthesize traits = _traits;
@synthesize block = _block;
@synthesize headingLevel = _headingLevel;
@synthesize indent = _indent;
@synthesize href = _href;
@synthesize imageSource = _imageSource;

- (BOOL)hasSameLookAs:(RDTextRun *)other {
    return !self.imageSource && !other.imageSource && self.traits == other.traits &&
           self.block == other.block && self.headingLevel == other.headingLevel &&
           self.indent == other.indent && Same(self.href, other.href);
}

/// A new run that looks like this one, with an empty range.
- (RDTextRun *)lookAlike {
    RDTextRun *run = [[RDTextRun alloc] init];
    run.traits = self.traits;
    run.block = self.block;
    run.headingLevel = self.headingLevel;
    run.indent = self.indent;
    run.href = self.href;
    run.imageSource = self.imageSource;
    return run;
}

- (NSString *)description {
    return
        [NSString stringWithFormat:@"<run %@ traits %lu block %lu>", NSStringFromRange(self.range),
                                   (unsigned long)self.traits, (unsigned long)self.block];
}

@end

/// Collects the string, runs and source mapping while a chapter is walked. Whitespace is held back
/// as a "pending space" and paragraph breaks as a "pending break", so neither is written at the
/// start or end of a paragraph.
@interface RDTextFlowBuilder : NSObject {
  @private
    NSMutableData *_characters; // unichar
    NSMutableData *_segments;   // RDTextSegment
    NSMutableArray *_runs;
    NSMutableArray *_styles; // RDTextRun looks; the last is current
    NSMutableDictionary *_anchors;
    NSUInteger _source;
    BOOL _pendingSpace;
    NSUInteger _pendingSpaceSource; // NSNotFound: a space the flow adds itself
    BOOL _pendingBreak;
    BOOL _atBlockStart;
}
@end

@implementation RDTextFlowBuilder

- (instancetype)init {
    if ((self = [super init])) {
        _characters = [[NSMutableData alloc] init];
        _segments = [[NSMutableData alloc] init];
        _runs = [[NSMutableArray alloc] init];
        _styles = [[NSMutableArray alloc] initWithObjects:[[RDTextRun alloc] init], nil];
        _anchors = [[NSMutableDictionary alloc] init];
        _atBlockStart = YES;
    }
    return self;
}

- (NSUInteger)length {
    return _characters.length / sizeof(unichar);
}

- (RDTextRun *)style {
    return _styles.lastObject;
}

- (void)pushStyle:(RDTextRun *)style {
    [_styles addObject:style];
}

- (void)popStyle {
    [_styles removeLastObject];
}

- (void)emit:(unichar)c source:(NSUInteger)source {
    NSUInteger index = self.length;
    [_characters appendBytes:&c length:sizeof c];
    RDTextRun *last = _runs.lastObject;
    if (last && [last hasSameLookAs:self.style]) {
        last.range = NSMakeRange(last.range.location, last.range.length + 1);
    } else {
        RDTextRun *run = [self.style lookAlike];
        run.range = NSMakeRange(index, 1);
        [_runs addObject:run];
    }
    if (source == NSNotFound)
        return;
    NSUInteger count = _segments.length / sizeof(RDTextSegment);
    RDTextSegment *segments = (RDTextSegment *)_segments.mutableBytes;
    if (count && segments[count - 1].index + segments[count - 1].length == index &&
        segments[count - 1].source + segments[count - 1].length == source) {
        segments[count - 1].length++;
    } else {
        RDTextSegment segment = {index, source, 1};
        [_segments appendBytes:&segment length:sizeof segment];
    }
}

/// Writes what is held back before something visible.
- (void)flush {
    if (_pendingBreak && self.length)
        [self emit:'\n' source:NSNotFound];
    _pendingBreak = NO;
    if (_pendingSpace)
        [self emit:' ' source:_pendingSpaceSource];
    _pendingSpace = NO;
}

- (void)appendText:(NSString *)text {
    BOOL pre = self.style.block == RDTextBlockPreformatted;
    NSUInteger length = text.length;
    for (NSUInteger i = 0; i < length; i++) {
        unichar c = [text characterAtIndex:i];
        NSUInteger source = _source + i;
        if (pre) {
            if (c == '\r')
                continue;
            [self flush];
            [self emit:(c == '\n' ? 0x2028 : c) source:source];
            _atBlockStart = NO;
        } else if (IsCollapsible(c)) {
            if (!_atBlockStart && !_pendingSpace) {
                _pendingSpace = YES;
                _pendingSpaceSource = source;
            }
        } else {
            [self flush];
            [self emit:c source:source];
            _atBlockStart = NO;
        }
    }
    _source += length;
}

/// Text the flow adds itself, such as a list bullet.
- (void)insertText:(NSString *)text {
    [self flush];
    for (NSUInteger i = 0; i < text.length; i++)
        [self emit:[text characterAtIndex:i] source:NSNotFound];
}

- (void)breakBlock {
    _pendingBreak = YES;
    _pendingSpace = NO;
    _atBlockStart = YES;
}

- (void)lineBreak {
    [self flush];
    [self emit:0x2028 source:NSNotFound];
    _atBlockStart = YES;
}

- (void)softSpace {
    if (!_atBlockStart && !_pendingSpace) {
        _pendingSpace = YES;
        _pendingSpaceSource = NSNotFound;
    }
}

- (void)image:(NSString *)source {
    [self flush];
    RDTextRun *style = [self.style lookAlike];
    style.imageSource = source;
    [self pushStyle:style];
    [self emit:0xFFFC source:NSNotFound];
    [self popStyle];
    _atBlockStart = NO;
}

- (void)markAnchor:(NSString *)identifier {
    NSUInteger index = self.length + ((_pendingBreak && self.length) || _pendingSpace ? 1 : 0);
    if (![_anchors objectForKey:identifier])
        [_anchors setObject:[NSNumber numberWithUnsignedInteger:index] forKey:identifier];
}

- (NSString *)string {
    return [[NSString alloc] initWithCharacters:(const unichar *)_characters.bytes
                                         length:self.length];
}
- (NSArray *)runs {
    return _runs;
}
- (NSDictionary *)anchors {
    return _anchors;
}
- (NSData *)segments {
    return _segments;
}
- (NSUInteger)sourceLength {
    return _source;
}

@end

// ---- walking a parsed chapter ----

static NSSet *BlockNames(void) {
    static NSSet *names = nil;
    if (!names)
        names = [[NSSet alloc]
            initWithObjects:@"p", @"div", @"section", @"article", @"header", @"footer", @"aside",
                            @"nav", @"main", @"figure", @"figcaption", @"address", @"dl", @"dt",
                            @"dd", @"table", @"tr", @"hr", @"h1", @"h2", @"h3", @"h4", @"h5", @"h6",
                            @"ul", @"ol", @"li", @"blockquote", @"pre", @"center", @"body", nil];
    return names;
}

static RDTextTraits TraitOf(NSString *name) {
    if ([name isEqualToString:@"em"] || [name isEqualToString:@"i"] ||
        [name isEqualToString:@"cite"] || [name isEqualToString:@"var"] ||
        [name isEqualToString:@"dfn"])
        return RDTextTraitItalic;
    if ([name isEqualToString:@"strong"] || [name isEqualToString:@"b"])
        return RDTextTraitBold;
    if ([name isEqualToString:@"code"] || [name isEqualToString:@"tt"] ||
        [name isEqualToString:@"kbd"] || [name isEqualToString:@"samp"])
        return RDTextTraitMonospace;
    if ([name isEqualToString:@"u"] || [name isEqualToString:@"ins"])
        return RDTextTraitUnderline;
    if ([name isEqualToString:@"s"] || [name isEqualToString:@"strike"] ||
        [name isEqualToString:@"del"])
        return RDTextTraitStrike;
    if ([name isEqualToString:@"sup"])
        return RDTextTraitSuperscript;
    if ([name isEqualToString:@"sub"])
        return RDTextTraitSubscript;
    return 0;
}

/// `counters` holds one number per open list: 0 for bullets, else the next number.
static void Walk(RDXMLElement *element, RDTextFlowBuilder *builder, NSMutableArray *counters) {
    NSString *name = [element.name lowercaseString];
    if ([name isEqualToString:@"head"] || [name isEqualToString:@"script"] ||
        [name isEqualToString:@"style"] || [name isEqualToString:@"title"])
        return;
    BOOL block = [BlockNames() containsObject:name];
    BOOL list = [name isEqualToString:@"ul"] || [name isEqualToString:@"ol"];
    if (block)
        [builder breakBlock];
    else if ([name isEqualToString:@"td"] || [name isEqualToString:@"th"])
        [builder softSpace];
    NSString *identifier = [element attribute:@"id"];
    if (identifier.length)
        [builder markAnchor:identifier];

    RDTextRun *style = [builder.style lookAlike];
    style.traits |= TraitOf(name);
    if (name.length == 2 && [name characterAtIndex:0] == 'h' && [name characterAtIndex:1] >= '1' &&
        [name characterAtIndex:1] <= '6') {
        style.block = RDTextBlockHeading;
        style.headingLevel = [name characterAtIndex:1] - '0';
    } else if ([name isEqualToString:@"pre"]) {
        style.block = RDTextBlockPreformatted;
    } else if ([name isEqualToString:@"center"]) {
        style.block = RDTextBlockCentered;
    } else if ([name isEqualToString:@"li"]) {
        style.block = RDTextBlockListItem;
    } else if (block && style.block != RDTextBlockListItem) {
        style.block = RDTextBlockParagraph;
        style.headingLevel = 0;
    }
    if (list || [name isEqualToString:@"blockquote"] || [name isEqualToString:@"dd"])
        style.indent++;
    if ([name isEqualToString:@"a"] && [element attribute:@"href"])
        style.href = [element attribute:@"href"];
    [builder pushStyle:style];

    if ([name isEqualToString:@"li"]) {
        NSUInteger number = [(NSNumber *)counters.lastObject unsignedIntegerValue];
        [builder insertText:number ? [NSString stringWithFormat:@"%lu. ", (unsigned long)number]
                                   : @"• "];
        if (number)
            [counters replaceObjectAtIndex:counters.count - 1
                                withObject:[NSNumber numberWithUnsignedInteger:number + 1]];
    } else if ([name isEqualToString:@"br"]) {
        [builder lineBreak];
    } else if ([name isEqualToString:@"img"] || [name isEqualToString:@"image"]) {
        NSString *source = [element attribute:@"src"] ?: [element attribute:@"href"];
        if (source.length)
            [builder image:source];
    }
    if (list)
        [counters
            addObject:[NSNumber numberWithUnsignedInteger:[name isEqualToString:@"ol"] ? 1 : 0]];
    for (id item in element.content) {
        if ([item isKindOfClass:[NSString class]])
            [builder appendText:item];
        else
            Walk(item, builder, counters);
    }
    if (list)
        [counters removeLastObject];
    [builder popStyle];
    if (block)
        [builder breakBlock];
}

// ---- the fallback for markup that is not XML ----

static BOOL HasPrefixAt(NSString *text, NSUInteger i, NSString *prefix) {
    return text.length - i >= prefix.length &&
           [text compare:prefix
                 options:NSCaseInsensitiveSearch
                   range:NSMakeRange(i, prefix.length)] == NSOrderedSame;
}

static NSUInteger EndOf(NSString *text, NSUInteger i, NSString *marker) {
    NSRange end = [text rangeOfString:marker
                              options:NSCaseInsensitiveSearch
                                range:NSMakeRange(i, text.length - i)];
    return end.location == NSNotFound ? text.length : NSMaxRange(end);
}

static NSString *DecodeEntity(NSString *entity) {
    if ([entity hasPrefix:@"#x"] || [entity hasPrefix:@"#X"]) {
        unsigned value = 0;
        [[NSScanner scannerWithString:[entity substringFromIndex:2]] scanHexInt:&value];
        return value && value < 0x10000 ? [NSString stringWithFormat:@"%C", (unichar)value] : @"?";
    }
    if ([entity hasPrefix:@"#"]) {
        int value = [[entity substringFromIndex:1] intValue];
        return value > 0 && value < 0x10000 ? [NSString stringWithFormat:@"%C", (unichar)value]
                                            : @"?";
    }
    NSDictionary *named =
        [NSDictionary dictionaryWithObjectsAndKeys:@"&", @"amp", @"<", @"lt", @">", @"gt", @"\"",
                                                   @"quot", @"'", @"apos", @" ", @"nbsp", nil];
    return [named objectForKey:entity] ?: @"?";
}

/// Counts source characters exactly as +[RDChapterHTML textLengthOfChapterData:] does, so offsets
/// agree; block-level tags break paragraphs, everything else about markup is dropped.
static void ScanBrokenMarkup(NSString *text, RDTextFlowBuilder *builder) {
    text = [text stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
    NSUInteger length = text.length;
    NSRange body = [text rangeOfString:@"<body" options:NSCaseInsensitiveSearch];
    NSUInteger i = body.location == NSNotFound ? 0 : EndOf(text, body.location, @">");
    NSSet *blocks = BlockNames();
    while (i < length) {
        unichar c = [text characterAtIndex:i];
        if (c == '<') {
            if (HasPrefixAt(text, i, @"<!--")) {
                i = EndOf(text, i, @"-->");
            } else if (HasPrefixAt(text, i, @"<script")) {
                i = EndOf(text, i, @"</script>");
            } else if (HasPrefixAt(text, i, @"<style")) {
                i = EndOf(text, i, @"</style>");
            } else {
                NSUInteger end = EndOf(text, i, @">");
                NSUInteger start =
                    i + 1 < length && [text characterAtIndex:i + 1] == '/' ? i + 2 : i + 1;
                NSUInteger stop = start;
                while (stop < end && [[NSCharacterSet letterCharacterSet]
                                         characterIsMember:[text characterAtIndex:stop]])
                    stop++;
                if (stop < end && [text characterAtIndex:stop] >= '1' &&
                    [text characterAtIndex:stop] <= '6')
                    stop++;
                NSString *name =
                    [[text substringWithRange:NSMakeRange(start, stop - start)] lowercaseString];
                if ([name isEqualToString:@"br"])
                    [builder lineBreak];
                else if ([blocks containsObject:name])
                    [builder breakBlock];
                i = end;
            }
        } else if (c == '&') {
            NSRange semicolon =
                [text rangeOfString:@";"
                            options:0
                              range:NSMakeRange(i, MIN((NSUInteger)10, length - i))];
            if (semicolon.location == NSNotFound) {
                [builder appendText:@"&"];
                i++;
            } else {
                NSString *decoded = DecodeEntity(
                    [text substringWithRange:NSMakeRange(i + 1, semicolon.location - i - 1)]);
                [builder appendText:[decoded substringToIndex:1]];
                i = NSMaxRange(semicolon);
            }
        } else {
            NSUInteger stop = i;
            while (stop < length && [text characterAtIndex:stop] != '<' &&
                   [text characterAtIndex:stop] != '&')
                stop++;
            [builder appendText:[text substringWithRange:NSMakeRange(i, stop - i)]];
            i = stop;
        }
    }
}

@interface RDTextFlow ()
- (instancetype)initWithBuilder:(RDTextFlowBuilder *)builder;
@end

@implementation RDTextFlow

@synthesize string = _string;
@synthesize runs = _runs;
@synthesize anchors = _anchors;

+ (RDTextFlow *)flowWithChapterData:(NSData *)data {
    RDTextFlowBuilder *builder = [[RDTextFlowBuilder alloc] init];
    RDXMLElement *root = [RDXMLElement parseData:data error:NULL];
    if (root) {
        RDXMLElement *body = [[root descendantsNamed:@"body"] firstObject] ?: root;
        Walk(body, builder, [NSMutableArray array]);
    } else {
        NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]
                             ?: [[NSString alloc] initWithData:data
                                                      encoding:NSISOLatin1StringEncoding]
                             ?: @"";
        ScanBrokenMarkup(text, builder);
    }
    return [[RDTextFlow alloc] initWithBuilder:builder];
}

- (instancetype)initWithBuilder:(RDTextFlowBuilder *)builder {
    if ((self = [super init])) {
        _string = [builder.string copy];
        _runs = [builder.runs copy];
        _anchors = [builder.anchors copy];
        _segments = [builder.segments copy];
        _sourceLength = builder.sourceLength;
    }
    return self;
}

- (NSUInteger)segmentCount {
    return _segments.length / sizeof(RDTextSegment);
}

- (NSUInteger)sourceOffsetAtIndex:(NSUInteger)index {
    const RDTextSegment *segments = (const RDTextSegment *)_segments.bytes;
    for (NSUInteger i = 0; i < self.segmentCount; i++) {
        if (segments[i].index + segments[i].length <= index)
            continue;
        return segments[i].index <= index ? segments[i].source + (index - segments[i].index)
                                          : segments[i].source;
    }
    return _sourceLength;
}

/// Whether the character at `i` belongs to a word: a letter or digit, or an apostrophe or hyphen
/// with word characters on both sides.
static BOOL IsWordCharacter(NSString *string, NSUInteger i) {
    NSCharacterSet *letters = [NSCharacterSet alphanumericCharacterSet];
    unichar c = [string characterAtIndex:i];
    if ([letters characterIsMember:c])
        return YES;
    if (c != '\'' && c != 0x2019 && c != '-')
        return NO;
    return i > 0 && i + 1 < string.length &&
           [letters characterIsMember:[string characterAtIndex:i - 1]] &&
           [letters characterIsMember:[string characterAtIndex:i + 1]];
}

- (NSRange)wordRangeAtIndex:(NSUInteger)index {
    if (index >= _string.length)
        return NSMakeRange(_string.length, 0);
    if (!IsWordCharacter(_string, index))
        return NSMakeRange(index, 1);
    NSUInteger start = index, end = index + 1;
    while (start > 0 && IsWordCharacter(_string, start - 1))
        start--;
    while (end < _string.length && IsWordCharacter(_string, end))
        end++;
    return NSMakeRange(start, end - start);
}

- (NSUInteger)paragraphStartAtIndex:(NSUInteger)index {
    NSUInteger start = MIN(index, _string.length);
    while (start > 0 && [_string characterAtIndex:start - 1] != '\n')
        start--;
    return start;
}

- (NSRange)rangeOfHighlightFrom:(NSUInteger)start to:(NSUInteger)end quote:(NSString *)quote {
    NSUInteger from = [self indexAtSourceOffset:start];
    NSUInteger to = MAX(from, [self indexAtSourceOffset:end]);
    NSRange stored = NSMakeRange(from, to - from);
    // The match check only saves a search (the nearest copy would be this one): no test can see it.
    if (!quote.length || [[_string substringWithRange:stored] isEqualToString:quote])
        return stored;
    NSRange best = NSMakeRange(NSNotFound, 0);
    NSUInteger bestDistance = NSUIntegerMax, length = _string.length;
    NSRange search = NSMakeRange(0, length);
    while (search.length) {
        NSRange found = [_string rangeOfString:quote options:0 range:search];
        if (found.location == NSNotFound)
            break;
        NSUInteger distance = found.location > from ? found.location - from : from - found.location;
        if (distance < bestDistance) {
            best = found;
            bestDistance = distance;
        }
        if (found.location > from)
            break; // later copies are only further away (a saving no test can see)
        search = NSMakeRange(found.location + 1, length - found.location - 1);
    }
    return best.location == NSNotFound ? stored : best;
}

- (NSUInteger)indexAtSourceOffset:(NSUInteger)offset {
    const RDTextSegment *segments = (const RDTextSegment *)_segments.bytes;
    for (NSUInteger i = 0; i < self.segmentCount; i++) {
        if (segments[i].source + segments[i].length <= offset)
            continue;
        return segments[i].source <= offset ? segments[i].index + (offset - segments[i].source)
                                            : segments[i].index;
    }
    return _string.length;
}

@end
