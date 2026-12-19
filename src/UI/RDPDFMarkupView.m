#import "RDPDFMarkupView.h"
#import "RDTextPageView.h"

@implementation RDPDFMarkupView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.opaque = NO;
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        self.contentMode = UIViewContentModeRedraw;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    }
    return self;
}

- (void)setPageText:(RDPageText *)pageText {
    _pageText = pageText;
    [self setNeedsDisplay];
}

- (void)setHighlights:(NSArray<RDHighlight *> *)highlights {
    _highlights = [highlights copy];
    [self setNeedsDisplay];
}

- (void)setSelection:(NSRange)selection {
    _selection = selection;
    [self setNeedsDisplay];
}

- (CGFloat)scaleX {
    return self.pageSize.width > 0 ? self.bounds.size.width / self.pageSize.width : 1;
}

- (CGFloat)scaleY {
    return self.pageSize.height > 0 ? self.bounds.size.height / self.pageSize.height : 1;
}

- (CGPoint)pagePointFromViewPoint:(CGPoint)point {
    return CGPointMake(point.x / [self scaleX], point.y / [self scaleY]);
}

- (CGRect)viewRectForBox:(RDBox *)box {
    return CGRectMake(box.x0 * [self scaleX], box.y0 * [self scaleY],
                      (box.x1 - box.x0) * [self scaleX], (box.y1 - box.y0) * [self scaleY]);
}

/// A highlight's range, kept inside the page text.
- (NSRange)rangeOfHighlight:(RDHighlight *)highlight {
    NSUInteger length = self.pageText.length;
    NSUInteger start = MIN(highlight.start, length), end = MIN(highlight.end, length);
    return NSMakeRange(start, end > start ? end - start : 0);
}

- (CGRect)rectForRange:(NSRange)range {
    CGRect union_ = CGRectNull;
    for (RDBox *box in [self.pageText boxesForRange:range])
        union_ = CGRectUnion(union_, [self viewRectForBox:box]);
    return union_;
}

- (NSArray<NSValue *> *)lineRectsForRange:(NSRange)range {
    NSMutableArray *lines = [NSMutableArray array];
    for (RDBox *box in [self.pageText boxesForRange:range])
        [lines addObject:[NSValue valueWithCGRect:[self viewRectForBox:box]]];
    return lines;
}

- (RDHighlight *)highlightAtPoint:(CGPoint)point {
    RDHighlight *found = nil;
    for (RDHighlight *highlight in self.highlights)
        for (RDBox *box in [self.pageText boxesForRange:[self rangeOfHighlight:highlight]])
            if (CGRectContainsPoint(CGRectInset([self viewRectForBox:box], -2, -2), point))
                found = highlight;
    return found;
}

/// Where a note's icon goes: at the right edge of the page, level with the first line.
- (CGRect)iconRectForHighlight:(RDHighlight *)highlight {
    RDBox *first = [[self.pageText boxesForRange:[self rangeOfHighlight:highlight]] firstObject];
    if (!first)
        return CGRectNull;
    CGRect line = [self viewRectForBox:first];
    return CGRectMake(self.bounds.size.width - 28, CGRectGetMidY(line) - 11, 22, 22);
}

- (CGRect)noteIconRectForHighlight:(RDHighlight *)highlight {
    return [self iconRectForHighlight:highlight];
}

- (RDHighlight *)noteIconAtPoint:(CGPoint)point {
    for (RDHighlight *highlight in self.highlights) {
        if (!highlight.note.length)
            continue;
        CGRect icon = [self iconRectForHighlight:highlight];
        if (!CGRectIsNull(icon) && CGRectContainsPoint(CGRectInset(icon, -12, -12), point))
            return highlight;
    }
    return nil;
}

- (void)fillRange:(NSRange)range {
    for (RDBox *box in [self.pageText boxesForRange:range])
        [[UIBezierPath bezierPathWithRoundedRect:[self viewRectForBox:box] cornerRadius:3] fill];
}

- (void)drawRect:(CGRect)rect {
    if (!self.pageText)
        return;
    for (RDHighlight *highlight in self.highlights) {
        [[RDTextPageView highlightColor:highlight.colorIndex] setFill];
        [self fillRange:[self rangeOfHighlight:highlight]];
    }
    if (self.selection.length) {
        [self.selectionColor ?: [UIColor colorWithRed:0.25 green:0.5 blue:1 alpha:0.3] setFill];
        [self fillRange:self.selection];
    }
    for (RDHighlight *highlight in self.highlights) {
        if (!highlight.note.length)
            continue;
        CGRect icon = [self iconRectForHighlight:highlight];
        if (CGRectIsNull(icon))
            continue;
        [[[RDTextPageView highlightColor:highlight.colorIndex] colorWithAlphaComponent:0.95]
            setFill];
        [[UIBezierPath bezierPathWithOvalInRect:icon] fill];
        NSDictionary *attributes = @{
            NSFontAttributeName : [UIFont boldSystemFontOfSize:13],
            NSForegroundColorAttributeName : [UIColor colorWithWhite:0.15 alpha:1]
        };
        CGSize size = [@"✎" sizeWithAttributes:attributes];
        [@"✎" drawAtPoint:CGPointMake(CGRectGetMidX(icon) - size.width / 2,
                                      CGRectGetMidY(icon) - size.height / 2)
            withAttributes:attributes];
    }
}

@end
