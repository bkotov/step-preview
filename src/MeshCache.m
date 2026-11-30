#import "MeshCache.h"
#import <CommonCrypto/CommonDigest.h>

NSURL *MeshCacheFile(NSURL *directory, NSData *source) {
    if (!directory) return nil;
    CC_SHA256_CTX ctx;
    CC_SHA256_Init(&ctx);
    for (NSUInteger offset = 0; offset < source.length;) {
        CC_LONG length = (CC_LONG)MIN(source.length - offset, UINT32_MAX);
        CC_SHA256_Update(&ctx, (const uint8_t *)source.bytes + offset, length);
        offset += length;
    }
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256_Final(digest, &ctx);
    NSMutableString *name = [NSMutableString stringWithString:@"v6-"];
    for (NSUInteger i = 0; i < sizeof(digest); i++) [name appendFormat:@"%02x", digest[i]];
    // Version the filename when mesh quality or stored materials change. All
    // versions share one directory and eviction budget.
    NSURL *folder = [directory URLByAppendingPathComponent:@"STEPPreview/Meshes-v1" isDirectory:YES];
    return [folder URLByAppendingPathComponent:name];
}

SCNNode *ReadMeshCache(NSURL *file) {
    if (!file) return nil;
    NSData *data = [NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:nil];
    if (!data) return nil;
    SCNNode *model = [NSKeyedUnarchiver unarchivedObjectOfClass:SCNNode.class fromData:data error:nil];
    if (!model.childNodes.count) return nil;
    [NSFileManager.defaultManager setAttributes:@{NSFileModificationDate:NSDate.date}
        ofItemAtPath:file.path error:nil];
    return model;
}

void WriteMeshCache(NSURL *file, SCNNode *model) {
    if (!file) return;
    const NSUInteger budget = 128 * 1024 * 1024;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:model requiringSecureCoding:YES error:nil];
    if (!data || data.length > budget) return;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *folder = file.URLByDeletingLastPathComponent;
    if (![fm createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil]) return;
    if (![data writeToURL:file options:NSDataWritingAtomic error:nil]) return;

    NSArray *keys = @[NSURLFileSizeKey, NSURLContentModificationDateKey];
    NSArray<NSURL *> *files = [fm contentsOfDirectoryAtURL:folder includingPropertiesForKeys:keys
        options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];
    NSMutableArray *entries = [NSMutableArray array];
    NSUInteger total = 0;
    for (NSURL *url in files) {
        NSDictionary *info = [url resourceValuesForKeys:keys error:nil];
        if (!info[NSURLFileSizeKey] || !info[NSURLContentModificationDateKey]) continue;
        total += [info[NSURLFileSizeKey] unsignedIntegerValue];
        [entries addObject:@{@"url":url, @"size":info[NSURLFileSizeKey], @"date":info[NSURLContentModificationDateKey]}];
    }
    if (total <= budget && entries.count <= 128) return;
    [entries sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"date" ascending:YES]]];
    NSUInteger count = entries.count;
    for (NSDictionary *entry in entries) {
        if (total <= budget && count <= 128) break;
        if ([fm removeItemAtURL:entry[@"url"] error:nil]) {
            total -= [entry[@"size"] unsignedIntegerValue];
            count--;
        }
    }
}
