#import "RDBookCache.h"
#import "RDEPUBFixture.h"
#import "RDTest.h"
#import <unistd.h>

static int gCounter = 0;

static NSString *FreshDirectory(void) {
    NSString *path = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"rd-cache-%d-%d", getpid(),
                                                                  gCounter++]];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    [[NSFileManager defaultManager] createDirectoryAtPath:path
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    return path;
}

static NSString *WriteEPUB(NSData *data) {
    NSString *path = [FreshDirectory() stringByAppendingPathComponent:@"book.epub"];
    [data writeToFile:path atomically:YES];
    return path;
}

static BOOL Exists(NSString *path) {
    return [[NSFileManager defaultManager] fileExistsAtPath:path];
}

RDTest(aBookIsUnpackedIntoItsOwnFolder) {
    RDBookCache *cache = [RDBookCache cacheAtPath:FreshDirectory()];
    NSString *epub = WriteEPUB([RDEPUBFixture epubDataWithTitle:@"T" author:nil cover:nil]);
    NSError *error = nil;
    NSString *directory = [cache directoryForEPUBAtPath:epub identifier:@"abc123" error:&error];
    RDAssertTrue(directory != nil);
    RDAssertTrue(error == nil);
    RDAssertTrue([directory hasSuffix:@"abc123"]);
    RDAssertTrue(Exists([directory stringByAppendingPathComponent:@"META-INF/container.xml"]));
    RDAssertTrue(Exists([directory stringByAppendingPathComponent:@"ch1.xhtml"]));
    RDAssertTrue(Exists([directory stringByAppendingPathComponent:@"content.opf"]));
}

RDTest(anUnpackedBookIsNotUnpackedAgain) {
    RDBookCache *cache = [RDBookCache cacheAtPath:FreshDirectory()];
    NSString *epub = WriteEPUB([RDEPUBFixture epubDataWithTitle:@"T" author:nil cover:nil]);
    NSString *directory = [cache directoryForEPUBAtPath:epub identifier:@"id1" error:NULL];
    NSString *chapter = [directory stringByAppendingPathComponent:@"ch1.xhtml"];
    [@"edited" writeToFile:chapter atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    NSString *again = [cache directoryForEPUBAtPath:epub identifier:@"id1" error:NULL];
    RDAssertEqualObjects(directory, again);
    RDAssertEqualObjects(@"edited", [NSString stringWithContentsOfFile:chapter
                                                              encoding:NSUTF8StringEncoding
                                                                 error:NULL]);
}

RDTest(aHalfFinishedUnpackIsRedoneNotTrusted) {
    NSString *root = FreshDirectory();
    RDBookCache *cache = [RDBookCache cacheAtPath:root];
    NSString *epub = WriteEPUB([RDEPUBFixture epubDataWithTitle:@"T" author:nil cover:nil]);
    // What a crash mid-unpack would leave: the folder exists, with some files, but was never
    // finished.
    NSString *folder = [root stringByAppendingPathComponent:@"id2"];
    [[NSFileManager defaultManager] createDirectoryAtPath:folder
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    [@"stale" writeToFile:[folder stringByAppendingPathComponent:@"leftover.txt"]
               atomically:YES
                 encoding:NSUTF8StringEncoding
                    error:NULL];
    NSString *directory = [cache directoryForEPUBAtPath:epub identifier:@"id2" error:NULL];
    RDAssertTrue(Exists([directory stringByAppendingPathComponent:@"ch1.xhtml"]));
    RDAssertTrue(!Exists([directory stringByAppendingPathComponent:@"leftover.txt"]));
}

RDTest(aFailedUnpackLeavesNothingBehind) {
    NSString *root = FreshDirectory();
    RDBookCache *cache = [RDBookCache cacheAtPath:root];
    NSError *error = nil;
    RDAssertTrue([cache directoryForEPUBAtPath:WriteEPUB([@"not a zip"
                                                   dataUsingEncoding:NSUTF8StringEncoding])
                                    identifier:@"bad"
                                         error:&error] == nil);
    RDAssertTrue(error != nil);
    RDAssertEqualInt(
        0, [[NSFileManager defaultManager] contentsOfDirectoryAtPath:root error:NULL].count);
    error = nil;
    RDAssertTrue([cache directoryForEPUBAtPath:@"/nonexistent/rd.epub"
                                    identifier:@"gone"
                                         error:&error] == nil);
    RDAssertTrue(error != nil);
}

RDTest(identifiersCannotEscapeTheCacheFolder) {
    NSString *root = FreshDirectory();
    RDBookCache *cache = [RDBookCache cacheAtPath:root];
    NSString *epub = WriteEPUB([RDEPUBFixture epubDataWithTitle:@"T" author:nil cover:nil]);
    NSString *escaped =
        [[root stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"escape"];
    [[NSFileManager defaultManager] removeItemAtPath:escaped
                                               error:NULL]; // a leftover from an earlier broken run
    for (NSString *identifier in @[ @"../escape", @"a/b", @"", @".." ]) {
        NSError *error = nil;
        RDAssertTrue([cache directoryForEPUBAtPath:epub identifier:identifier error:&error] == nil);
        RDAssertTrue(error != nil);
    }
    RDAssertTrue(!Exists(escaped));
    [[NSFileManager defaultManager] removeItemAtPath:escaped error:NULL];
}

RDTest(aCachedBookCanBeRemoved) {
    RDBookCache *cache = [RDBookCache cacheAtPath:FreshDirectory()];
    NSString *epub = WriteEPUB([RDEPUBFixture epubDataWithTitle:@"T" author:nil cover:nil]);
    NSString *directory = [cache directoryForEPUBAtPath:epub identifier:@"id3" error:NULL];
    [cache removeCacheForIdentifier:@"id3"];
    RDAssertTrue(!Exists(directory));
    [cache removeCacheForIdentifier:@"never existed"]; // harmless
    [cache removeCacheForIdentifier:@"../etc"];        // and cannot reach outside
}

RDTest(removingCannotReachOutsideTheCacheFolder) {
    NSString *root = FreshDirectory();
    RDBookCache *cache = [RDBookCache cacheAtPath:root];
    NSString *neighbour = [[root stringByDeletingLastPathComponent]
        stringByAppendingPathComponent:@"rd-cache-neighbour"];
    [[NSFileManager defaultManager] createDirectoryAtPath:neighbour
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:NULL];
    [cache removeCacheForIdentifier:@"../rd-cache-neighbour"];
    RDAssertTrue(Exists(neighbour));
    [[NSFileManager defaultManager] removeItemAtPath:neighbour error:NULL];
}
