#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, RDPaintResult) {
    RDPaintResultPainted, ///< clean margins and something written inside them: a finished page
    RDPaintResultBlank, ///< clean margins and nothing inside them: not painted yet, or a page that
                        ///< really is empty
    RDPaintResultBadMargins, ///< the edges are not the page colour (dark or half painted), or the
                             ///< data is unusable
};

/// Decides whether a picture of a page can be trusted, from the picture shrunk to a small grid. The
/// iPad takes a moment to paint a page, and a picture taken too early comes out dark or half done;
/// saved and shown later, it looks like the page "darkening". The page margins are empty, so they
/// must be the page colour, and a real page has ink.
@interface RDPaintCheck : NSObject

/// `grid` holds columns x rows cells of RGBA bytes (the picture averaged down, row by row from the
/// top). The outer ring of cells is the margin and must match the background colour; the cells
/// inside show whether anything was painted.
+ (RDPaintResult)checkGrid:(nullable NSData *)grid
                   columns:(NSUInteger)columns
                      rows:(NSUInteger)rows
             backgroundRed:(uint8_t)red
                     green:(uint8_t)green
                      blue:(uint8_t)blue;

@end

NS_ASSUME_NONNULL_END
