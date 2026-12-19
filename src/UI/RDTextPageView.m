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

- (void)drawRect:(CGRect)rect {
    NSLayoutManager *layoutManager = self.chapter.layoutManager;
    NSRange glyphs =
        [layoutManager glyphRangeForTextContainer:[self.chapter containerForPage:self.page]];
    [layoutManager drawBackgroundForGlyphRange:glyphs atPoint:self.textOrigin];
    [layoutManager drawGlyphsForGlyphRange:glyphs atPoint:self.textOrigin];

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
