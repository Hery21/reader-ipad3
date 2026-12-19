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

+ (UIImage *)sun {
    return Icon(^{
        Stroke([UIBezierPath bezierPathWithOvalInRect:CGRectMake(7, 7, 10, 10)]);
        for (int ray = 0; ray < 8; ray++) {
            CGFloat angle = ray * M_PI / 4, c = cos(angle), s = sin(angle);
            UIBezierPath *path = [UIBezierPath bezierPath];
            [path moveToPoint:CGPointMake(12 + c * 8, 12 + s * 8)];
            [path addLineToPoint:CGPointMake(12 + c * 11, 12 + s * 11)];
            Stroke(path);
        }
    });
}

+ (UIImage *)moon {
    return Icon(^{
        // A disc with a bite taken out of it by a second disc (even-odd fill).
        UIBezierPath *path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(3, 3, 18, 18)];
        [path appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(9, 1, 16, 16)]];
        path.usesEvenOddFillRule = YES;
        [path fill];
    });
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
