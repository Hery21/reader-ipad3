#import "RDLibraryIcons.h"

/// A 24 x 24 pt template image drawn by `draw` (in black, 2 pt strokes).
static UIImage *Icon(void (^draw)(void)) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), NO, 0);
    [[UIColor blackColor] set];
    draw();
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

static void Stroke(UIBezierPath *path) {
    path.lineWidth = 2;
    path.lineCapStyle = kCGLineCapRound;
    [path stroke];
}

@implementation RDLibraryIcons

+ (UIImage *)search {
    return Icon(^{
        Stroke([UIBezierPath bezierPathWithOvalInRect:CGRectMake(3, 3, 12, 12)]);
        UIBezierPath *handle = [UIBezierPath bezierPath];
        [handle moveToPoint:CGPointMake(13, 13)];
        [handle addLineToPoint:CGPointMake(20, 20)];
        Stroke(handle);
    });
}

+ (UIImage *)grid {
    return Icon(^{
        for (int row = 0; row < 2; row++)
            for (int column = 0; column < 2; column++)
                [[UIBezierPath
                    bezierPathWithRoundedRect:CGRectMake(3 + column * 10, 3 + row * 10, 8, 8)
                                 cornerRadius:2] fill];
    });
}

+ (UIImage *)list {
    return Icon(^{
        for (int line = 0; line < 3; line++) {
            UIBezierPath *path = [UIBezierPath bezierPath];
            [path moveToPoint:CGPointMake(4, 6 + line * 6)];
            [path addLineToPoint:CGPointMake(20, 6 + line * 6)];
            Stroke(path);
        }
    });
}

+ (UIImage *)filter {
    return Icon(^{
        CGFloat widths[3] = {16, 11, 6};
        for (int line = 0; line < 3; line++) {
            UIBezierPath *path = [UIBezierPath bezierPath];
            [path moveToPoint:CGPointMake(12 - widths[line] / 2, 6 + line * 6)];
            [path addLineToPoint:CGPointMake(12 + widths[line] / 2, 6 + line * 6)];
            Stroke(path);
        }
    });
}

/// A 28 x 28 pt picture drawn in colour by `draw`, kept as drawn.
static UIImage *ColourIcon(void (^draw)(void)) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(28, 28), NO, 0);
    draw();
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIImage *)sun {
    return ColourIcon(^{
        UIColor *yellow = [UIColor colorWithRed:1 green:0.76 blue:0.12 alpha:1];
        [yellow set];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(8.5, 8.5, 11, 11)] fill];
        for (int ray = 0; ray < 8; ray++) {
            CGFloat angle = ray * M_PI / 4, c = cos(angle), s = sin(angle);
            UIBezierPath *path = [UIBezierPath bezierPath];
            [path moveToPoint:CGPointMake(14 + c * 9, 14 + s * 9)];
            [path addLineToPoint:CGPointMake(14 + c * 12.5, 14 + s * 12.5)];
            path.lineWidth = 2.2;
            path.lineCapStyle = kCGLineCapRound;
            [path stroke];
        }
    });
}

+ (UIImage *)moon {
    return ColourIcon(^{
        // A disc, then a second disc cut out of it (cleared), leaving a crescent.
        [[UIColor colorWithRed:0.62 green:0.69 blue:0.84 alpha:1] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(4, 4, 20, 20)] fill];
        CGContextSetBlendMode(UIGraphicsGetCurrentContext(), kCGBlendModeClear);
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(10.5, 0.5, 18, 18)] fill];
    });
}

+ (UIImage *)check {
    return Icon(^{
        UIBezierPath *tick = [UIBezierPath bezierPath];
        [tick moveToPoint:CGPointMake(5, 13)];
        [tick addLineToPoint:CGPointMake(10, 18)];
        [tick addLineToPoint:CGPointMake(19, 6)];
        Stroke(tick);
    });
}

+ (UIImage *)cornerMaskWithRadius:(CGFloat)radius {
    CGFloat side = radius * 2 + 2;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), NO, 0);
    [[UIColor blackColor] setFill];
    UIRectFill(CGRectMake(0, 0, side, side));
    CGContextSetBlendMode(UIGraphicsGetCurrentContext(), kCGBlendModeClear);
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, side, side)
                                cornerRadius:radius] fill];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [[image resizableImageWithCapInsets:UIEdgeInsetsMake(radius, radius, radius, radius)]
        imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

+ (UIImage *)clear {
    return Icon(^{
        Stroke([UIBezierPath bezierPathWithOvalInRect:CGRectMake(3, 3, 18, 18)]);
        UIBezierPath *cross = [UIBezierPath bezierPath];
        [cross moveToPoint:CGPointMake(9, 9)];
        [cross addLineToPoint:CGPointMake(15, 15)];
        [cross moveToPoint:CGPointMake(15, 9)];
        [cross addLineToPoint:CGPointMake(9, 15)];
        Stroke(cross);
    });
}

@end
