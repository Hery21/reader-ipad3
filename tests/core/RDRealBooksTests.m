// Smoke tests against real books in samples/ (gitignored). They skip quietly when there are none,
// so a checkout without samples still passes. On the host the working directory is tests/.
#import "RDEPUBPackage.h"
#import "RDTest.h"
#import "RDZipArchive.h"

static NSArray *SampleEPUBs(void) {
    NSString *folder = @"../samples";
    NSMutableArray *paths = [NSMutableArray array];
    for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder
                                                                               error:NULL]) {
        if ([[name pathExtension] isEqualToString:@"epub"])
            [paths addObject:[folder stringByAppendingPathComponent:name]];
    }
    return paths;
}

RDTest(realBooksOpenWithAReadingOrderAndContents) {
    for (NSString *path in SampleEPUBs()) {
        NSError *error = nil;
        RDZipArchive *archive = [RDZipArchive archiveAtPath:path error:&error];
        RDEPUBPackage *package =
            archive ? [RDEPUBPackage packageWithArchive:archive error:&error] : nil;
        if (!package)
            RDTestFail(
                __FILE__, __LINE__,
                [NSString stringWithFormat:@"%@ did not open: %@", path.lastPathComponent, error]);
        if (!package)
            continue;
        if (package.title.length == 0)
            RDTestFail(__FILE__, __LINE__,
                       [NSString stringWithFormat:@"%@ has no title", path.lastPathComponent]);
        if (package.spine.count < 3)
            RDTestFail(__FILE__, __LINE__,
                       [NSString stringWithFormat:@"%@ spine has %lu items", path.lastPathComponent,
                                                  (unsigned long)package.spine.count]);
        if (package.toc.count < 3)
            RDTestFail(__FILE__, __LINE__,
                       [NSString stringWithFormat:@"%@ contents has %lu entries",
                                                  path.lastPathComponent,
                                                  (unsigned long)package.toc.count]);
        for (RDEPUBItem *item in package.spine) {
            NSData *data = [archive dataForEntry:item.path error:&error];
            if (data.length == 0)
                RDTestFail(__FILE__, __LINE__,
                           [NSString stringWithFormat:@"%@: %@ unreadable: %@",
                                                      path.lastPathComponent, item.path, error]);
        }
        NSUInteger linked = 0;
        for (RDEPUBTOCEntry *entry in package.toc)
            if (entry.spineIndex != NSNotFound)
                linked++;
        if (linked * 2 < package.toc.count)
            RDTestFail(
                __FILE__, __LINE__,
                [NSString stringWithFormat:@"%@: only %lu of %lu contents entries reach a chapter",
                                           path.lastPathComponent, (unsigned long)linked,
                                           (unsigned long)package.toc.count]);
        printf("  [real book] %s: \"%s\" by %s, %lu chapters, %lu contents entries (%lu "
               "reachable), cover %s\n",
               path.lastPathComponent.UTF8String, package.title.UTF8String,
               package.author.UTF8String ?: "?", (unsigned long)package.spine.count,
               (unsigned long)package.toc.count, (unsigned long)linked,
               package.coverPath ? "yes" : "no");
    }
}
