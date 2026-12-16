#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, RDJSONFileStatus) {
    RDJSONFileMissing,    ///< there is no file
    RDJSONFileRead,       ///< the file held valid JSON
    RDJSONFileNotJSON,    ///< the file exists and was read, but its bytes are not JSON
    RDJSONFileUnreadable, ///< something is at the path but it could not be read (a folder, no
                          ///< permission)
};

/// The file handling shared by everything the app keeps as JSON: read it, set a bad one aside,
/// write it atomically. What the JSON *means* is up to the caller.
@interface RDJSONFile : NSObject

/// The parsed object, or nil with `status` saying why.
+ (nullable id)readPath:(NSString *)path status:(RDJSONFileStatus *)status;

/// Moves the file to `path` + ".bad", replacing an older copy, so the original bytes are kept. NO
/// if it fails.
+ (BOOL)setAsideFileAtPath:(NSString *)path;

/// Writes `object` as readable JSON, atomically, creating folders as needed.
+ (BOOL)writeObject:(id)object toPath:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
