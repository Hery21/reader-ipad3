#import "RDLibrary.h"
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// What happened to one file in the inbox.
@interface RDInboxResult : NSObject {
  @private
    NSString *_fileName;
    RDBook *_book;
    BOOL _isNew;
    NSError *_error;
}
- (instancetype)initWithFileName:(NSString *)fileName
                            book:(nullable RDBook *)book
                           isNew:(BOOL)isNew
                           error:(nullable NSError *)error;
@property (nonatomic, readonly) NSString *fileName;
/// The book now in the library, or nil if the file could not be imported.
@property (nonatomic, readonly, nullable) RDBook *book;
/// NO if the library already had this book.
@property (nonatomic, readonly) BOOL isNew;
@property (nonatomic, readonly, nullable) NSError *error;
@end

/// A folder where books are dropped over USB (or arrive through "Open in..."), imported on launch.
@interface RDInbox : NSObject

/// Imports every .epub and .pdf directly inside `folder`, in file name order. A file that was
/// imported, or was already in the library, is deleted from the folder; a file that failed stays,
/// with its error. Anything else in the folder is left alone. A missing folder is simply empty.
+ (NSArray<RDInboxResult *> *)importFolderAtPath:(NSString *)folder
                                     intoLibrary:(RDLibrary *)library;

@end

NS_ASSUME_NONNULL_END
