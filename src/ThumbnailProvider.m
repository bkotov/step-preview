#import <QuickLookThumbnailing/QuickLookThumbnailing.h>
#import <Metal/Metal.h>
#import "StepModel.h"

@interface ThumbnailProvider : QLThumbnailProvider
@end

@implementation ThumbnailProvider
- (void)provideThumbnailForFileRequest:(QLFileThumbnailRequest *)request
                     completionHandler:(void (^)(QLThumbnailReply *, NSError *))handler {
    // Finder may request a whole folder at once. Bound concurrent STEP imports.
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("local.steppreview.thumbnails", DISPATCH_QUEUE_SERIAL);
    });
    dispatch_async(queue, ^{
        @autoreleasepool {
            NSError *error = nil;
            NSURL *url = request.fileURL;
            BOOL scoped = [url startAccessingSecurityScopedResource];
            SCNNode *model = LoadStepModel(url, nil, &error);
            if (scoped) [url stopAccessingSecurityScopedResource];
            if (!model) { handler(nil, error); return; }

            SCNRenderer *renderer = [SCNRenderer rendererWithDevice:MTLCreateSystemDefaultDevice() options:nil];
            SCNNode *camera;
            renderer.scene = CreateStepScene(model, &camera);
            renderer.scene.background.contents = NSColor.clearColor;
            renderer.pointOfView = camera;
            CGFloat side = MIN(request.maximumSize.width, request.maximumSize.height);
            CGFloat pixels = ceil(side * request.scale);
            NSImage *image = [renderer snapshotAtTime:0 withSize:CGSizeMake(pixels, pixels)
                                     antialiasingMode:SCNAntialiasingModeMultisampling4X];
            CGImageRef bitmap = [image CGImageForProposedRect:NULL context:nil hints:nil];
            if (!bitmap) {
                handler(nil, [NSError errorWithDomain:@"StepPreview" code:2
                    userInfo:@{NSLocalizedDescriptionKey: @"Could not render the STEP thumbnail."}]);
                return;
            }
            // The system executes the drawing block after this autorelease pool drains.
            id retainedBitmap = CFBridgingRelease(CGImageRetain(bitmap));
            handler([QLThumbnailReply replyWithContextSize:CGSizeMake(side, side) drawingBlock:^BOOL(CGContextRef ctx) {
                CGContextDrawImage(ctx, CGRectMake(0, 0, side, side), (__bridge CGImageRef)retainedBitmap);
                return YES;
            }], nil);
        }
    });
}
@end
