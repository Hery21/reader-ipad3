#import "RDTextPageView.h"

@interface RDTextPageView ()
@property (nonatomic) CGPoint textOrigin;
@property (nonatomic, copy) NSString *footer;
@property (nonatomic, strong) UIColor *footerColor;
@end

@implementation RDTextPageView

- (instancetype)initWithFrame:(CGRect)frame
                      chapter:(RDTextChapter *)chapter
                 chapterIndex:(NSUInteger)chapterIndex
                         page:(NSUInteger)page
                   textOrigin:(CGPoint)textOrigin
                       footer:(NSString *)footer
                  footerColor:(UIColor *)footerColor {
    if ((self = [super initWithFrame:frame])) {
        _chapter = chapter;
        _chapterIndex = chapterIndex;
        _page = page;
        _textOrigin = textOrigin;
        _footer = [footer copy];
        _footerColor = footerColor;
        self.opaque = YES;
        self.backgroundColor = chapter.backgroundColor;
        self.contentMode = UIViewContentModeRedraw;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    }
    return self;
}

- (void)setSelection:(NSRange)selection {
    _selection = selection;
    [self setNeedsDisplay];
}

- (void)setBookmarked:(BOOL)bookmarked {
    _bookmarked = bookmarked;
    [self setNeedsDisplay];
}

+ (UIImage *)ribbonImage {
    static UIImage *image = nil;
    if (!image) {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(40, 60), NO, 0);
        UIBezierPath *path = [UIBezierPath bezierPath];
        [path moveToPoint:CGPointMake(0, 0)];
        [path addLineToPoint:CGPointMake(40, 0)];
        [path addLineToPoint:CGPointMake(40, 60)];
        [path addLineToPoint:CGPointMake(20, 48)];
        [path addLineToPoint:CGPointMake(0, 60)];
        [path closePath];
        [[UIColor colorWithRed:0.85 green:0.25 blue:0.25 alpha:1] setFill];
        [path fill];
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    }
    return image;
}

- (void)drawRibbon {
    [[RDTextPageView ribbonImage] drawAtPoint:CGPointMake(self.bounds.size.width - 72, 0)];
}

- (void)setHighlights:(NSArray<RDHighlight *> *)highlights {
    _highlights = [highlights copy];
    [self setNeedsDisplay];
}

/// Highlight colours, by colourIndex: yellow, green, blue, pink, orange.
static UIColor *HighlightColor(NSUInteger index) {
    static const CGFloat rgb[][3] = {
        {1, 0.86, 0.2}, {0.45, 0.85, 0.4}, {0.4, 0.7, 1}, {1, 0.5, 0.7}, {1, 0.65, 0.3}};
    const CGFloat *c = rgb[MIN(index, (NSUInteger)4)];
    return [UIColor colorWithRed:c[0] green:c[1] blue:c[2] alpha:0.4];
}

+ (UIColor *)highlightColor:(NSUInteger)index {
    return HighlightColor(index);
}

- (NSTextContainer *)container {
    return [self.chapter containerForPage:self.page];
}

/// A highlight's characters in this chapter's flow.
- (NSRange)rangeOfHighlight:(RDHighlight *)highlight {
    // shortcut: a repaired place is found again on every draw, never saved; save it if books with
    // drifted highlights turn up.
    return [self.chapter.flow rangeOfHighlightFrom:highlight.start
                                                to:highlight.end
                                             quote:highlight.quote];
}

/// Calls `body` with each box (in this view) covering the part of `range` on this page.
- (void)enumerateRectsForCharacterRange:(NSRange)range usingBlock:(void (^)(CGRect rect))body {
    NSRange onPage = NSIntersectionRange(range, [self.chapter characterRangeOfPage:self.page]);
    if (onPage.length == 0)
        return;
    NSLayoutManager *layoutManager = self.chapter.layoutManager;
    NSRange glyphs = [layoutManager glyphRangeForCharacterRange:onPage actualCharacterRange:NULL];
    CGPoint origin = self.textOrigin;
    [layoutManager enumerateEnclosingRectsForGlyphRange:glyphs
                               withinSelectedGlyphRange:glyphs
                                        inTextContainer:self.container
                                             usingBlock:^(CGRect rect, BOOL *stop) {
                                                 body(CGRectOffset(rect, origin.x, origin.y));
                                             }];
}

- (NSArray<NSValue *> *)lineRectsForCharacterRange:(NSRange)range {
    NSMutableArray *lines = [NSMutableArray array];
    [self enumerateRectsForCharacterRange:range
                               usingBlock:^(CGRect rect) {
                                   [lines addObject:[NSValue valueWithCGRect:rect]];
                               }];
    return lines;
}

- (CGRect)rectForCharacterRange:(NSRange)range {
    __block CGRect box = CGRectNull;
    [self enumerateRectsForCharacterRange:range
                               usingBlock:^(CGRect rect) {
                                   box = CGRectUnion(box, rect);
                               }];
    return box;
}

- (NSUInteger)characterIndexAtPoint:(CGPoint)point nearest:(BOOL)nearest {
    NSLayoutManager *layoutManager = self.chapter.layoutManager;
    if ([layoutManager glyphRangeForTextContainer:self.container].length == 0)
        return NSNotFound;
    CGPoint inText = CGPointMake(point.x - self.textOrigin.x, point.y - self.textOrigin.y);
    NSUInteger glyph = [layoutManager glyphIndexForPoint:inText inTextContainer:self.container];
    if (!nearest) {
        CGRect box = [layoutManager boundingRectForGlyphRange:NSMakeRange(glyph, 1)
                                              inTextContainer:self.container];
        if (!CGRectContainsPoint(CGRectInset(box, -10, -10), inText))
            return NSNotFound;
    }
    return [layoutManager characterIndexForGlyphAtIndex:glyph];
}

- (RDHighlight *)highlightAtPoint:(CGPoint)point {
    NSUInteger index = [self characterIndexAtPoint:point nearest:NO];
    if (index == NSNotFound)
        return nil;
    for (RDHighlight *highlight in self.highlights)
        if (NSLocationInRange(index, [self rangeOfHighlight:highlight]))
            return highlight;
    return nil;
}

- (CGRect)rectForHighlight:(RDHighlight *)highlight {
    return [self rectForCharacterRange:[self rangeOfHighlight:highlight]];
}

/// The notes whose highlights start on this page, grouped by paragraph, in reading order.
- (NSArray<NSArray<RDHighlight *> *> *)noteGroups {
    NSRange page = [self.chapter characterRangeOfPage:self.page];
    NSMutableArray *groups = [NSMutableArray array];
    NSUInteger lastParagraph = NSNotFound;
    for (RDHighlight *highlight in self.highlights) { // already in reading order
        NSUInteger start = [self rangeOfHighlight:highlight].location;
        if (!highlight.note.length || !NSLocationInRange(start, page))
            continue;
        NSUInteger paragraph = [self.chapter.flow paragraphStartAtIndex:start];
        if (paragraph != lastParagraph)
            [groups addObject:[NSMutableArray array]];
        [groups.lastObject addObject:highlight];
        lastParagraph = paragraph;
    }
    return groups;
}

/// Where a group's icon goes: in the right margin, level with its first note's first line.
- (CGRect)iconRectForGroup:(NSArray<RDHighlight *> *)group {
    RDHighlight *first = group.firstObject;
    CGRect line =
        [self rectForCharacterRange:NSMakeRange([self rangeOfHighlight:first].location, 1)];
    CGFloat size = 22;
    CGFloat centerX =
        MIN(self.bounds.size.width - self.textOrigin.x / 2, self.bounds.size.width - size / 2 - 2);
    return CGRectMake(centerX - size / 2, CGRectGetMidY(line) - size / 2, size, size);
}

- (CGRect)iconRectForNotes:(NSArray<RDHighlight *> *)notes {
    return [self iconRectForGroup:notes];
}

- (NSArray<RDHighlight *> *)notesAtPoint:(CGPoint)point {
    for (NSArray *group in self.noteGroups)
        if (CGRectContainsPoint(CGRectInset([self iconRectForGroup:group], -12, -12), point))
            return group;
    return nil;
}

- (void)drawNoteIcons {
    for (NSArray<RDHighlight *> *group in self.noteGroups) {
        CGRect icon = [self iconRectForGroup:group];
        [[HighlightColor(group.firstObject.colorIndex) colorWithAlphaComponent:0.95] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:icon] fill];
        NSString *mark =
            group.count > 1 ? [NSString stringWithFormat:@"%lu", (unsigned long)group.count] : @"✎";
        NSDictionary *attributes = @{
            NSFontAttributeName : [UIFont boldSystemFontOfSize:13],
            NSForegroundColorAttributeName : [UIColor colorWithWhite:0.15 alpha:1]
        };
        CGSize size = [mark sizeWithAttributes:attributes];
        [mark drawAtPoint:CGPointMake(CGRectGetMidX(icon) - size.width / 2,
                                      CGRectGetMidY(icon) - size.height / 2)
            withAttributes:attributes];
    }
}

- (void)drawRect:(CGRect)rect {
    for (RDHighlight *highlight in self.highlights) {
        [HighlightColor(highlight.colorIndex) setFill];
        [self enumerateRectsForCharacterRange:[self rangeOfHighlight:highlight]
                                   usingBlock:^(CGRect box) {
                                       [[UIBezierPath bezierPathWithRoundedRect:box
                                                                   cornerRadius:3] fill];
                                   }];
    }
    if (self.selection.length) {
        [self.selectionColor ?: [UIColor colorWithRed:0.25 green:0.5 blue:1 alpha:0.3] setFill];
        [self enumerateRectsForCharacterRange:self.selection
                                   usingBlock:^(CGRect box) {
                                       [[UIBezierPath bezierPathWithRoundedRect:box
                                                                   cornerRadius:3] fill];
                                   }];
    }
    NSLayoutManager *layoutManager = self.chapter.layoutManager;
    NSRange glyphs = [layoutManager glyphRangeForTextContainer:self.container];
    [layoutManager drawBackgroundForGlyphRange:glyphs atPoint:self.textOrigin];
    [layoutManager drawGlyphsForGlyphRange:glyphs atPoint:self.textOrigin];
    [self drawNoteIcons];
    if (self.bookmarked)
        [self drawRibbon];

    NSDictionary *attributes = @{
        NSFontAttributeName : [UIFont systemFontOfSize:12],
        NSForegroundColorAttributeName : self.footerColor
    };
    CGSize size = [self.footer sizeWithAttributes:attributes];
    [self.footer drawAtPoint:CGPointMake((self.bounds.size.width - size.width) / 2,
                                         self.bounds.size.height - 30)
              withAttributes:attributes];
}

@end

@implementation RDTextPageBackView

- (instancetype)initWithFrame:(CGRect)frame front:(RDTextPageView *)front {
    if ((self = [super initWithFrame:frame])) {
        _front = front;
        self.opaque = YES;
        self.backgroundColor = front.chapter.backgroundColor;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    }
    return self;
}

@end
