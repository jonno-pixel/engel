#pragma once
#include <stdint.h>
#include <stdbool.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct CEControl CEControl;
typedef void (*CEEvent)(void *user, int32_t kind, const char *bytes, int32_t count, int64_t number);
CEControl *ce_control_create(void);
void ce_control_stop(CEControl *control);
void ce_control_destroy(CEControl *control);
// events: 0 status, 1 exact prompt, 2 output bytes/token id, 3 diagnostic,
// 4 terminal reason, 5 error, 6 template, 7 actual context, 8 prompt token count.
void ce_generate(CEControl *control, const char *path, const char *const *roles,
 const char *const *texts, int32_t count, const char *raw, const char *custom_template,
 uint32_t context, int32_t gpu_layers, int32_t threads, float temperature,
 int32_t top_k, float top_p, float repeat, uint32_t seed, CEEvent event, void *user);
#ifdef __cplusplus
}
#endif
