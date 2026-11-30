#import <QuickLookUI/QuickLookUI.h>
#import "StepModel.h"
#import <os/log.h>

// Keep Space and Escape available to the Quick Look panel during mouse interaction.
@interface ModelView : SCNView
@end
@implementation ModelView
- (BOOL)acceptsFirstResponder { return NO; }
@end

@interface PreviewController : NSViewController <QLPreviewingController>
@end

@implementation PreviewController
- (void)loadView {
    SCNView *view = [[ModelView alloc] initWithFrame:NSMakeRect(0, 0, 760, 560)];
    // Let Quick Look supply the same appearance-dependent backdrop as its STL viewer.
    view.backgroundColor = NSColor.clearColor;
    view.antialiasingMode = SCNAntialiasingModeMultisampling4X;
    view.allowsCameraControl = YES;
    self.view = view;
    self.preferredContentSize = view.frame.size;
}

- (void)preparePreviewOfFileAtURL:(NSURL *)url completionHandler:(void (^)(NSError *))handler {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        BOOL scoped = [url startAccessingSecurityScopedResource];
        NSURL *cache = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
        SCNNode *model = LoadStepModel(url, cache, &error);
        if (scoped) [url stopAccessingSecurityScopedResource];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!model) {
                NSView *view = self.view;
                NSTextField *message = [NSTextField wrappingLabelWithString:
                    [NSString stringWithFormat:@"Unable to preview this STEP file.\n%@", error.localizedDescription]];
                message.alignment = NSTextAlignmentCenter;
                message.textColor = NSColor.labelColor;
                message.translatesAutoresizingMaskIntoConstraints = NO;
                [view addSubview:message];
                [NSLayoutConstraint activateConstraints:@[
                    [message.centerXAnchor constraintEqualToAnchor:view.centerXAnchor],
                    [message.centerYAnchor constraintEqualToAnchor:view.centerYAnchor],
                    [message.widthAnchor constraintLessThanOrEqualToAnchor:view.widthAnchor multiplier:0.85]
                ]];
            } else {
                SCNView *view = (SCNView *)self.view;
                SCNNode *camera;
                view.scene = CreateStepScene(model, &camera);
                view.pointOfView = camera;
                view.defaultCameraController.target = SCNVector3Make(0, 0, 0);
            }
            os_log_info(OS_LOG_DEFAULT, "STEP preview prepared with %lu meshes", (unsigned long)model.childNodes.count);
            handler(nil);
        });
    });
}
@end
