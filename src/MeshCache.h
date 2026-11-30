#import <SceneKit/SceneKit.h>

// Store only the imported model. Camera and lights are rebuilt for each view.
NSURL *MeshCacheFile(NSURL *directory, NSData *source);
SCNNode *ReadMeshCache(NSURL *file);
void WriteMeshCache(NSURL *file, SCNNode *model);
