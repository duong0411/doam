#import "LeafNcnnPlugin.h"
#import <stdint.h>
#import <stdlib.h>

void LeafNcnnTouch(void) {
  volatile intptr_t keep = 0;
  keep ^= (intptr_t)(void*)&leaf_ncnn_init;
  keep ^= (intptr_t)(void*)&leaf_ncnn_release;
  keep ^= (intptr_t)(void*)&leaf_ncnn_classify;
  keep ^= (intptr_t)(void*)&leaf_ncnn_input_size;
  if (keep == 0x7fffffff) {
    abort();
  }
}

@implementation LeafNcnnPlugin
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
  LeafNcnnTouch();
}
@end
