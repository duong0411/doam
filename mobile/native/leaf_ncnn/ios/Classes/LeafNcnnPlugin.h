#import <Flutter/Flutter.h>

#ifdef __cplusplus
extern "C" {
#endif
void LeafNcnnTouch(void);
int leaf_ncnn_init(const char*, const char*);
void leaf_ncnn_release(void);
int leaf_ncnn_classify(const unsigned char*, int, int, float*);
int leaf_ncnn_input_size(void);
#ifdef __cplusplus
}
#endif

@interface LeafNcnnPlugin : NSObject <FlutterPlugin>
@end
