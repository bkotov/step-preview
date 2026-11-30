#import <SceneKit/SceneKit.h>

SCNNode *LoadStepModel(NSURL *file, NSURL *cacheDirectory, NSError **error);
SCNScene *CreateStepScene(SCNNode *model, SCNNode **pointOfView);
