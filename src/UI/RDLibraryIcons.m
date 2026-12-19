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

+ (UIImage *)back {
    return Icon(^{
        UIBezierPath *chevron = [UIBezierPath bezierPath];
        [chevron moveToPoint:CGPointMake(15, 5)];
        [chevron addLineToPoint:CGPointMake(8, 12)];
        [chevron addLineToPoint:CGPointMake(15, 19)];
        Stroke(chevron);
    });
}

/// `text` drawn centred in the 24 pt icon, in the template colour.
static void DrawGlyph(NSString *text, UIFont *font) {
    NSDictionary *attributes = @{NSFontAttributeName : font};
    CGSize size = [text sizeWithAttributes:attributes];
    [text drawAtPoint:CGPointMake((24 - size.width) / 2, (24 - size.height) / 2)
        withAttributes:attributes];
}

+ (UIImage *)textSettings {
    return Icon(^{
        DrawGlyph(@"Aa", [UIFont fontWithName:@"Georgia-Bold" size:16]);
    });
}

+ (UIImage *)contents {
    return Icon(^{
        for (int line = 0; line < 3; line++) {
            CGFloat y = 6 + line * 6;
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(3.5, y - 1.5, 3, 3)] fill];
            UIBezierPath *path = [UIBezierPath bezierPath];
            [path moveToPoint:CGPointMake(10, y)];
            [path addLineToPoint:CGPointMake(20, y)];
            Stroke(path);
        }
    });
}

+ (UIImage *)highlighter {
    return Icon(^{
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSaveGState(context);
        CGContextTranslateCTM(context, 13, 10);
        CGContextRotateCTM(context, M_PI / 4);
        // The pen: a body, and a chisel tip.
        Stroke([UIBezierPath bezierPathWithRoundedRect:CGRectMake(-3.5, -8, 7, 11)
                                          cornerRadius:1.5]);
        UIBezierPath *tip = [UIBezierPath bezierPath];
        [tip moveToPoint:CGPointMake(-3.5, 3)];
        [tip addLineToPoint:CGPointMake(-1.5, 8)];
        [tip addLineToPoint:CGPointMake(1.5, 8)];
        [tip addLineToPoint:CGPointMake(3.5, 3)];
        [tip fill];
        CGContextRestoreGState(context);
        UIBezierPath *stroke = [UIBezierPath bezierPath];
        [stroke moveToPoint:CGPointMake(3, 21)];
        [stroke addLineToPoint:CGPointMake(13, 21)];
        Stroke(stroke);
    });
}

static UIBezierPath *RibbonPath(void) {
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(7, 3.5)];
    [path addLineToPoint:CGPointMake(17, 3.5)];
    [path addLineToPoint:CGPointMake(17, 20.5)];
    [path addLineToPoint:CGPointMake(12, 16)];
    [path addLineToPoint:CGPointMake(7, 20.5)];
    [path closePath];
    path.lineJoinStyle = kCGLineJoinRound;
    return path;
}

+ (UIImage *)bookmark {
    return Icon(^{
        Stroke(RibbonPath());
    });
}

+ (UIImage *)bookmarkFilled {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), NO, 0);
    [[UIColor colorWithRed:0.88 green:0.38 blue:0.31 alpha:1] setFill];
    [RibbonPath() fill];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIImage *)notes {
    return Icon(^{
        UIBezierPath *bubble = [UIBezierPath bezierPath];
        [bubble appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(3.5, 4.5, 17, 12.5)
                                                      cornerRadius:3]];
        Stroke(bubble);
        UIBezierPath *tail = [UIBezierPath bezierPath];
        [tail moveToPoint:CGPointMake(8, 17)];
        [tail addLineToPoint:CGPointMake(8, 21)];
        [tail addLineToPoint:CGPointMake(12, 17)];
        Stroke(tail);
        for (int line = 0; line < 2; line++) {
            UIBezierPath *text = [UIBezierPath bezierPath];
            [text moveToPoint:CGPointMake(7.5, 9 + line * 4)];
            [text addLineToPoint:CGPointMake(16.5, 9 + line * 4)];
            text.lineWidth = 1.5;
            text.lineCapStyle = kCGLineCapRound;
            [text stroke];
        }
    });
}

+ (UIImage *)goToPage {
    return Icon(^{
        DrawGlyph(@"#", [UIFont boldSystemFontOfSize:19]);
    });
}

+ (UIImage *)pages {
    return Icon(^{
        for (int row = 0; row < 2; row++)
            for (int column = 0; column < 2; column++) {
                UIBezierPath *thumbnail = [UIBezierPath
                    bezierPathWithRoundedRect:CGRectMake(4 + column * 9.5, 3.5 + row * 9.5, 7, 8.5)
                                 cornerRadius:1.5];
                thumbnail.lineWidth = 1.8;
                [thumbnail stroke];
            }
    });
}

/// A 30 x 30 pt template image drawn by `draw` (in black).
static UIImage *LargeIcon(void (^draw)(void)) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(30, 30), NO, 0);
    [[UIColor blackColor] set];
    draw();
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

// The page turns draw sheets of paper as they are: upright rectangles, 3 wide to 4 tall.

+ (UIImage *)curlTurn {
    return LargeIcon(^{
        UIBezierPath *page = [UIBezierPath bezierPath];
        [page moveToPoint:CGPointMake(7.5, 5)];
        [page addLineToPoint:CGPointMake(22.5, 5)];
        [page addLineToPoint:CGPointMake(22.5, 17.5)];
        [page addLineToPoint:CGPointMake(15, 25)];
        [page addLineToPoint:CGPointMake(7.5, 25)];
        [page closePath];
        page.lineJoinStyle = kCGLineJoinRound;
        Stroke(page);
        // The turned-up corner.
        UIBezierPath *fold = [UIBezierPath bezierPath];
        [fold moveToPoint:CGPointMake(22.5, 17.5)];
        [fold addLineToPoint:CGPointMake(15, 17.5)];
        [fold addLineToPoint:CGPointMake(15, 25)];
        fold.lineJoinStyle = kCGLineJoinRound;
        Stroke(fold);
    });
}

+ (UIImage *)slideTurn {
    return LargeIcon(^{
        Stroke([UIBezierPath bezierPathWithRoundedRect:CGRectMake(2.5, 8, 10.5, 14)
                                          cornerRadius:1.5]);
        Stroke([UIBezierPath bezierPathWithRoundedRect:CGRectMake(17, 8, 10.5, 14)
                                          cornerRadius:1.5]);
    });
}

+ (UIImage *)scrollTurn {
    return LargeIcon(^{
        Stroke([UIBezierPath bezierPathWithRoundedRect:CGRectMake(10.5, 1.5, 9, 12)
                                          cornerRadius:1.5]);
        Stroke([UIBezierPath bezierPathWithRoundedRect:CGRectMake(10.5, 16.5, 9, 12)
                                          cornerRadius:1.5]);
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
