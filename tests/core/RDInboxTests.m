#import "RDEPUBFixture.h"
#import "RDInbox.h"
#import "RDLibrary.h"
#import "RDTest.h"
#import <unistd.h>

static int gCounter = 0;

static NSString *FreshDirectory(NSString *label) {
    NSString *path = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"rd-inbox-%@-%d-%d", label,
                                                                  getpid(), gCounter++]];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    [[NSFileManager defaultManager] createDirectoryAtPath:path
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    return path;
}

static void Put(NSString *folder, NSString *name, NSData *data) {
    [data writeToFile:[folder stringByAppendingPathComponent:name] atomically:YES];
}
static BOOL Exists(NSString *folder, NSString *name) {
    return [[NSFileManager defaultManager]
        fileExistsAtPath:[folder stringByAppendingPathComponent:name]];
}
static RDLibrary *NewLibrary(void) {
    return
        [RDLibrary libraryAtPath:[FreshDirectory(@"lib") stringByAppendingPathComponent:@"Library"]
                           error:NULL];
}

RDTest(theInboxImportsBooksAndEmptiesItself) {
    NSString *inbox = FreshDirectory(@"in");
    RDLibrary *library = NewLibrary();
    Put(inbox, @"a.epub", [RDEPUBFixture epubDataWithTitle:@"Alpha" author:nil cover:nil]);
    Put(inbox, @"B.PDF", [RDEPUBFixture pdfData]);
    NSArray *results = [RDInbox importFolderAtPath:inbox intoLibrary:library];
    RDAssertEqualInt(2, results.count);
    RDAssertEqualInt(2, library.books.count);
    for (RDInboxResult *result in results) {
        RDAssertTrue(result.book != nil);
        RDAssertTrue(result.error == nil);
        RDAssertTrue(result.isNew);
    }
    RDAssertTrue(!Exists(inbox, @"a.epub"));
    RDAssertTrue(!Exists(inbox, @"B.PDF"));
}

RDTest(aBookAlreadyInTheLibraryIsRemovedFromTheInboxAsNotNew) {
    NSString *inbox = FreshDirectory(@"in");
    RDLibrary *library = NewLibrary();
    NSData *data = [RDEPUBFixture epubDataWithTitle:@"Twice" author:nil cover:nil];
    Put(inbox, @"first.epub", data);
    [RDInbox importFolderAtPath:inbox intoLibrary:library];
    Put(inbox, @"second copy.epub", data);
    NSArray *results = [RDInbox importFolderAtPath:inbox intoLibrary:library];
    RDAssertEqualInt(1, results.count);
    RDAssertTrue(![[results objectAtIndex:0] isNew]);
    RDAssertEqualInt(1, library.books.count);
    RDAssertTrue(!Exists(inbox, @"second copy.epub"));
}

RDTest(aFileThatCannotBeImportedStaysInTheInboxWithItsError) {
    NSString *inbox = FreshDirectory(@"in");
    RDLibrary *library = NewLibrary();
    Put(inbox, @"broken.epub", [@"not a zip" dataUsingEncoding:NSUTF8StringEncoding]);
    Put(inbox, @"good.epub", [RDEPUBFixture epubDataWithTitle:@"Good" author:nil cover:nil]);
    NSArray *results = [RDInbox importFolderAtPath:inbox intoLibrary:library];
    RDAssertEqualInt(2, results.count);
    RDInboxResult *broken = [results objectAtIndex:0]; // by file name: broken, good
    RDAssertEqualObjects(@"broken.epub", broken.fileName);
    RDAssertTrue(broken.book == nil);
    RDAssertEqualInt(RDLibraryErrorInvalidBook, broken.error.code);
    RDAssertTrue(Exists(inbox, @"broken.epub"));
    RDAssertTrue(!Exists(inbox, @"good.epub"));
    RDAssertEqualInt(1, library.books.count);
}

RDTest(theInboxIgnoresFilesAndFoldersThatAreNotBooks) {
    NSString *inbox = FreshDirectory(@"in");
    RDLibrary *library = NewLibrary();
    Put(inbox, @"notes.txt", [@"hi" dataUsingEncoding:NSUTF8StringEncoding]);
    Put(inbox, @".DS_Store", [@"x" dataUsingEncoding:NSUTF8StringEncoding]);
    [[NSFileManager defaultManager]
              createDirectoryAtPath:[inbox stringByAppendingPathComponent:@"folder.epub"]
        withIntermediateDirectories:YES
                         attributes:nil
                              error:NULL];
    RDAssertEqualInt(0, [RDInbox importFolderAtPath:inbox intoLibrary:library].count);
    RDAssertTrue(Exists(inbox, @"notes.txt"));
    RDAssertTrue(Exists(inbox, @"folder.epub"));
    RDAssertEqualInt(0, library.books.count);
}

RDTest(aMissingInboxFolderIsNotAnError) {
    RDAssertEqualInt(
        0, [RDInbox importFolderAtPath:@"/nonexistent/rd-inbox" intoLibrary:NewLibrary()].count);
}
