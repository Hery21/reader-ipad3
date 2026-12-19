#import "RDPageScrubber.h"
#import "RDScrub.h"

static const CGFloat kInset = 24, kKnob = 28, kTrack = 4, kPreviewWidth = 84, kPreviewHeight = 112;

@interface RDPageScrubber ()
@property (nonatomic, strong) UIView *track, *fill, *knob, *bubble;
@property (nonatomic, strong) UIImageView *preview;
@property (nonatomic, strong) UILabel *label;
@property (nonatomic) BOOL dragging;
@property (nonatomic) NSUInteger touchedPage;
@end

@implementation RDPageScrubber

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.layer.cornerRadius = 22;
        _track = [[UIView alloc] init];
        _track.layer.cornerRadius = kTrack / 2;
        [self addSubview:_track];
        _fill = [[UIView alloc] init];
        _fill.layer.cornerRadius = kTrack / 2;
        [self addSubview:_fill];
        _knob = [[UIView alloc] init];
        _knob.layer.cornerRadius = kKnob / 2;
        _knob.layer.borderWidth = 3;
        [self addSubview:_knob];
        _bubble = [[UIView alloc] init];
        _bubble.layer.cornerRadius = 12;
        _bubble.layer.borderWidth = 1;
        _bubble.hidden = YES;
        [self addSubview:_bubble];
        _preview =
            [[UIImageView alloc] initWithFrame:CGRectMake(8, 8, kPreviewWidth, kPreviewHeight)];
        _preview.contentMode = UIViewContentModeScaleAspectFit;
        [_bubble addSubview:_preview];
        _label = [[UILabel alloc]
            initWithFrame:CGRectMake(0, 8 + kPreviewHeight + 4, kPreviewWidth + 16, 18)];
        _label.font = [UIFont boldSystemFontOfSize:13];
        _label.textAlignment = NSTextAlignmentCenter;
        [_bubble addSubview:_label];
        self.clipsToBounds = NO;
    }
    return self;
}

- (void)useInk:(UIColor *)ink paper:(UIColor *)paper accent:(UIColor *)accent {
    self.backgroundColor = [paper colorWithAlphaComponent:0.94];
    self.track.backgroundColor = [ink colorWithAlphaComponent:0.2];
    self.fill.backgroundColor = accent;
    self.knob.backgroundColor = accent;
    self.knob.layer.borderColor = paper.CGColor;
    self.bubble.backgroundColor = paper;
    self.bubble.layer.borderColor = [ink colorWithAlphaComponent:0.25].CGColor;
    self.label.textColor = ink;
    self.preview.backgroundColor = [ink colorWithAlphaComponent:0.06];
}

- (void)setPageCount:(NSUInteger)pageCount {
    _pageCount = pageCount;
    [self setNeedsLayout];
}

- (void)setPage:(NSUInteger)page {
    _page = page;
    if (!self.dragging)
        [self setNeedsLayout];
}

- (CGFloat)knobCentreForFraction:(double)fraction {
    return kInset + fraction * (self.bounds.size.width - 2 * kInset);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, middle = self.bounds.size.height / 2;
    self.track.frame = CGRectMake(kInset, middle - kTrack / 2, width - 2 * kInset, kTrack);
    NSUInteger shown = self.dragging ? self.touchedPage : self.page;
    CGFloat x = [self knobCentreForFraction:[RDScrub fractionOfPage:shown
                                                          pageCount:self.pageCount]];
    self.fill.frame = CGRectMake(kInset, middle - kTrack / 2, x - kInset, kTrack);
    self.knob.frame = CGRectMake(x - kKnob / 2, middle - kKnob / 2, kKnob, kKnob);
    CGFloat bubbleWidth = kPreviewWidth + 16, bubbleHeight = kPreviewHeight + 8 + 4 + 18 + 8;
    CGFloat bubbleX = MAX(0, MIN(width - bubbleWidth, x - bubbleWidth / 2));
    self.bubble.frame = CGRectMake(bubbleX, -bubbleHeight - 10, bubbleWidth, bubbleHeight);
}

// ---- touches ----

- (void)moveTo:(UITouch *)touch {
    CGFloat width = self.bounds.size.width - 2 * kInset;
    double fraction = width > 0 ? ([touch locationInView:self].x - kInset) / width : 0;
    NSUInteger page = [RDScrub pageAtFraction:fraction pageCount:self.pageCount];
    BOOL changed = !self.dragging || page != self.touchedPage;
    self.dragging = YES;
    self.touchedPage = page;
    self.label.text = [NSString
        stringWithFormat:@"%lu / %lu", (unsigned long)page + 1, (unsigned long)self.pageCount];
    self.bubble.hidden = NO;
    [self setNeedsLayout];
    if (changed) {
        self.preview.image = nil;
        if (self.onMove)
            self.onMove(page);
    }
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self moveTo:touches.anyObject];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self moveTo:touches.anyObject];
}

- (void)finishWithLift:(BOOL)lift {
    NSUInteger page = self.touchedPage;
    self.dragging = NO;
    self.bubble.hidden = YES;
    if (lift) {
        _page = page; // the knob stays where it was let go until the reader reports the page
        if (self.onLift)
            self.onLift(page);
    }
    [self setNeedsLayout];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self finishWithLift:YES];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self finishWithLift:NO];
}

- (void)showPreview:(UIImage *)image forPage:(NSUInteger)page {
    if (self.dragging && page == self.touchedPage)
        self.preview.image = image;
}

@end
