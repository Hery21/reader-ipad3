#import "RDSelectionHandles.h"

static const CGFloat kWidth = 44, kDot = 14, kReach = 16;

/// One handle: a stem the height of the line with a dot at its top (the start) or bottom (the end).
@interface RDHandleView : UIView
@property (nonatomic) BOOL start;
@property (nonatomic, strong) UIColor *colour;
@end

@implementation RDHandleView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)drawRect:(CGRect)rect {
    [self.colour setFill];
    CGFloat height = self.bounds.size.height, centre = self.bounds.size.width / 2;
    CGFloat dotY = self.start ? kDot / 2 : height - kDot / 2;
    CGFloat stemTop = self.start ? kDot / 2 : 0,
            stemBottom = self.start ? height : height - kDot / 2;
    UIRectFill(CGRectMake(centre - 1, stemTop, 2, stemBottom - stemTop));
    [[UIBezierPath
        bezierPathWithOvalInRect:CGRectMake(centre - kDot / 2, dotY - kDot / 2, kDot, kDot)] fill];
}

@end

@interface RDSelectionHandles ()
@property (nonatomic, weak) UIView *container;
@property (nonatomic, strong) RDHandleView *startHandle, *endHandle;
@property (nonatomic) CGFloat grab; // from where the finger went down to the middle of the line
@end

@implementation RDSelectionHandles

- (instancetype)initWithContainer:(UIView *)container {
    if ((self = [super init])) {
        _container = container;
        for (int i = 0; i < 2; i++) {
            RDHandleView *handle = [[RDHandleView alloc] initWithFrame:CGRectZero];
            handle.start = i == 0;
            handle.hidden = YES;
            UIPanGestureRecognizer *pan =
                [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)];
            [handle addGestureRecognizer:pan];
            [container addSubview:handle];
            if (i == 0)
                _startHandle = handle;
            else
                _endHandle = handle;
        }
    }
    return self;
}

- (void)setColour:(UIColor *)colour {
    _colour = colour;
    self.startHandle.colour = colour;
    self.endHandle.colour = colour;
    [self.startHandle setNeedsDisplay];
    [self.endHandle setNeedsDisplay];
}

- (void)showFirstLine:(CGRect)first lastLine:(CGRect)last {
    self.startHandle.frame =
        CGRectMake(CGRectGetMinX(first) - kWidth / 2, CGRectGetMinY(first) - kReach, kWidth,
                   first.size.height + kReach);
    self.endHandle.frame = CGRectMake(CGRectGetMaxX(last) - kWidth / 2, CGRectGetMinY(last), kWidth,
                                      last.size.height + kReach);
    for (UIView *handle in @[ self.startHandle, self.endHandle ]) {
        [self.container bringSubviewToFront:handle];
        handle.hidden = NO;
    }
    [self.startHandle setNeedsDisplay];
    [self.endHandle setNeedsDisplay];
}

- (void)hide {
    self.startHandle.hidden = YES;
    self.endHandle.hidden = YES;
}

- (void)pan:(UIPanGestureRecognizer *)pan {
    RDHandleView *handle = (RDHandleView *)pan.view;
    CGPoint here = [pan locationInView:self.container];
    switch (pan.state) {
    case UIGestureRecognizerStateBegan:
        // The finger holds the dot, but the text meant is the line beside the stem.
        self.grab = handle.start ? CGRectGetMinY(handle.frame) + kReach +
                                       (handle.bounds.size.height - kReach) / 2 - here.y
                                 : CGRectGetMinY(handle.frame) +
                                       (handle.bounds.size.height - kReach) / 2 - here.y;
        if (self.onBegan)
            self.onBegan(handle.start);
        break;
    case UIGestureRecognizerStateChanged:
        if (self.onMoved)
            self.onMoved(handle.start, CGPointMake(here.x, here.y + self.grab));
        break;
    default:
        if (self.onEnded)
            self.onEnded();
        break;
    }
}

@end
