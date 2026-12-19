#import <UIKit/UIKit.h>

/// A thin ring filled clockwise from the top to `progress`, with the percentage in the middle.
@interface RDProgressRingView : UIView
@property (nonatomic) double progress; // 0...1
@property (nonatomic, strong) UIColor *trackColor;
@property (nonatomic, strong) UIColor *fillColor;
@property (nonatomic, strong) UIColor *textColor;
@end
