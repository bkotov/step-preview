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

static const NSUInteger CacheByteLimit = 128 * 1024 * 1024;
static const NSUInteger CacheEntryLimit = 128;

static void TrimMeshCache(NSURL *folder) {
    NSFileManager *fm = NSFileManager.defaultManager;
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
    if (total <= CacheByteLimit && entries.count <= CacheEntryLimit) return;
    [entries sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"date" ascending:YES]]];
    NSUInteger count = entries.count;
    for (NSDictionary *entry in entries) {
        if (total <= CacheByteLimit && count <= CacheEntryLimit) break;
        if ([fm removeItemAtURL:entry[@"url"] error:nil]) {
            total -= [entry[@"size"] unsignedIntegerValue];
            count--;
        }
    }
}

void WriteMeshCache(NSURL *file, SCNNode *model) {
    if (!file) return;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:model requiringSecureCoding:YES error:nil];
    if (!data || data.length > CacheByteLimit) return;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *folder = file.URLByDeletingLastPathComponent;
    if (![fm createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil]) return;
    if (![data writeToURL:file options:NSDataWritingAtomic error:nil]) return;

    // The archive is complete and immediately readable. Directory enumeration
    // and eviction can finish after Finder displays the model.
    static dispatch_queue_t maintenance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        maintenance = dispatch_queue_create("local.steppreview.cache-maintenance",
            dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    });
    dispatch_async(maintenance, ^{ @autoreleasepool { TrimMeshCache(folder); } });
}
