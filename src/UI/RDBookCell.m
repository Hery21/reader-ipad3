#import "RDBookCell.h"

@implementation RDBookCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        CGFloat width = frame.size.width, coverHeight = floor(width * 1.5);
        _coverView = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, width, coverHeight)];
        _coverView.contentMode = UIViewContentModeScaleAspectFill;
        _coverView.clipsToBounds = YES;
        _coverView.backgroundColor = [UIColor colorWithWhite:0.9 alpha:1];
        _coverView.layer.borderColor = [UIColor colorWithWhite:0.8 alpha:1].CGColor;
        _coverView.layer.borderWidth = 0.5;
        [self.contentView addSubview:_coverView];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, coverHeight + 6, width, 36)];
        _titleLabel.font = [UIFont systemFontOfSize:13];
        _titleLabel.numberOfLines = 2;
        [self.contentView addSubview:_titleLabel];

        _progressLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, coverHeight + 42, width, 16)];
        _progressLabel.font = [UIFont systemFontOfSize:11];
        _progressLabel.textColor = [UIColor grayColor];
        [self.contentView addSubview:_progressLabel];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.coverView.image = nil;
    self.bookIdentifier = nil;
}

@end
