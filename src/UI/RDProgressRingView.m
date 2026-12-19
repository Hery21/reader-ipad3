#import "RDProgressRingView.h"

@interface RDProgressRingView ()
@property (nonatomic, strong) CAShapeLayer *track;
@property (nonatomic, strong) CAShapeLayer *fill;
@property (nonatomic, strong) UILabel *label;
@end

@implementation RDProgressRingView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _track = [CAShapeLayer layer];
        _fill = [CAShapeLayer layer];
        for (CAShapeLayer *layer in @[ _track, _fill ]) {
            layer.fillColor = nil;
            layer.lineWidth = 5;
            layer.lineCap = kCALineCapRound;
            [self.layer addSublayer:layer];
        }
        _label = [[UILabel alloc] init];
        _label.textAlignment = NSTextAlignmentCenter;
        _label.font = [UIFont fontWithName:@"Georgia-Bold" size:28];
        [self addSubview:_label];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = CGRectInset(self.bounds, 4, 4);
    UIBezierPath *circle =
        [UIBezierPath bezierPathWithArcCenter:CGPointMake(CGRectGetMidX(box), CGRectGetMidY(box))
                                       radius:box.size.width / 2
                                   startAngle:-M_PI_2
                                     endAngle:M_PI * 1.5
                                    clockwise:YES];
    self.track.path = circle.CGPath;
    self.fill.path = circle.CGPath;
    self.fill.strokeEnd = MAX(0, MIN(1, self.progress));
    self.label.frame = self.bounds;
    self.label.font = [UIFont fontWithName:@"Georgia-Bold"
                                      size:MAX(16, floor(self.bounds.size.width * 0.24))];
}

- (void)setProgress:(double)progress {
    _progress = progress;
    self.label.text = [NSString stringWithFormat:@"%.0f%%", MAX(0, MIN(1, progress)) * 100];
    [self setNeedsLayout];
}

- (void)setTrackColor:(UIColor *)color {
    _trackColor = color;
    self.track.strokeColor = color.CGColor;
}

- (void)setFillColor:(UIColor *)color {
    _fillColor = color;
    self.fill.strokeColor = color.CGColor;
}

- (void)setTextColor:(UIColor *)color {
    _textColor = color;
    self.label.textColor = color;
}

@end
