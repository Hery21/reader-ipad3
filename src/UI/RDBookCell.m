#import "RDBookCell.h"
#import "RDLibraryIcons.h"
#import "RDLibraryQuery.h"

static const CGFloat kBarHeight = 4, kLabelWidth = 62;

@interface RDBookCell ()
@property (nonatomic, strong) UIImageView *cornerMask;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *percentLabel;
@property (nonatomic, strong) UILabel *pdfBadge;
@property (nonatomic, strong) UIView *barTrack;
@property (nonatomic, strong) UIView *barFill;
@property (nonatomic) double progress;
@end

@implementation RDBookCell

+ (CGFloat)heightForWidth:(CGFloat)width {
    return floor(width * 1.5) + 10 + 18 + 6 + 16;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _coverView = [[UIImageView alloc] init];
        _coverView.layer.borderWidth = 0.5; // no masking: the corners are in the picture
        _coverView.layer.cornerRadius = 8;
        [self.contentView addSubview:_coverView];
        // Square pictures, rounded by an overlay in the colour behind them.
        _cornerMask = [[UIImageView alloc] initWithImage:[RDLibraryIcons cornerMaskWithRadius:8]];
        _cornerMask.autoresizingMask =
            UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [_coverView addSubview:_cornerMask];

        _pdfBadge = [[UILabel alloc] init];
        _pdfBadge.text = @"PDF";
        _pdfBadge.font = [UIFont boldSystemFontOfSize:10];
        _pdfBadge.textAlignment = NSTextAlignmentCenter;
        _pdfBadge.textColor = [UIColor whiteColor];
        _pdfBadge.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        _pdfBadge.layer.cornerRadius = 4;
        _pdfBadge.clipsToBounds = YES;
        [self.contentView addSubview:_pdfBadge];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont systemFontOfSize:14];
        [self.contentView addSubview:_titleLabel];

        _barTrack = [[UIView alloc] init];
        _barTrack.layer.cornerRadius = kBarHeight / 2;
        [self.contentView addSubview:_barTrack];
        _barFill = [[UIView alloc] init];
        _barFill.layer.cornerRadius = kBarHeight / 2;
        [_barTrack addSubview:_barFill];
        _percentLabel = [[UILabel alloc] init];
        _percentLabel.font = [UIFont systemFontOfSize:12];
        _percentLabel.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_percentLabel];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.coverView.image = nil;
    self.bookIdentifier = nil;
}

- (void)configureWithBook:(RDBook *)book theme:(RDLibraryTheme *)theme {
    self.bookIdentifier = book.identifier;
    self.coverView.layer.borderColor = theme.border.CGColor;
    self.cornerMask.tintColor = theme.background;
    self.titleLabel.text = book.title;
    self.titleLabel.textColor = theme.text;
    self.barTrack.backgroundColor = theme.border;
    self.barFill.backgroundColor = theme.accent;
    self.percentLabel.textColor = theme.secondary;
    self.pdfBadge.hidden = book.format != RDBookFormatPDF;
    RDBookStatus status = [RDLibraryQuery statusOfBook:book];
    self.percentLabel.text =
        status == RDBookStatusNew
            ? @"New"
            : (status == RDBookStatusFinished
                   ? @"Finished"
                   : [NSString stringWithFormat:@"%.0f%%", book.progress * 100]);
    self.progress = book.progress;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width, coverHeight = floor(width * 1.5);
    self.coverView.frame = CGRectMake(0, 0, width, coverHeight);
    self.cornerMask.frame = self.coverView.bounds;
    self.pdfBadge.frame = CGRectMake(8, coverHeight - 26, 38, 18);
    self.titleLabel.frame = CGRectMake(0, coverHeight + 10, width, 18);
    CGFloat rowTop = coverHeight + 10 + 18 + 6;
    self.barTrack.frame =
        CGRectMake(0, rowTop + (16 - kBarHeight) / 2, width - kLabelWidth - 8, kBarHeight);
    self.percentLabel.frame = CGRectMake(width - kLabelWidth, rowTop, kLabelWidth, 16);
    self.barFill.frame = CGRectMake(
        0, 0, self.barTrack.bounds.size.width * MAX(0, MIN(1, self.progress)), kBarHeight);
}

@end
