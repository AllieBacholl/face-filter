#ifndef TRAFFIC_SIGN_H
#define TRAFFIC_SIGN_H

#include <stdint.h>

#define TS_FEATURE_COUNT 216u
#define TS_REJECT_ID 255u
#define TS_MAX_IMAGE_SIDE 4096u
#define TS_MAX_STRIDE 65535u
#define TS_MAX_TEMPLATES 1024u

struct ts_template {
    uint8_t id;
    uint8_t features[TS_FEATURE_COUNT];
};

struct ts_result {
    uint8_t id;
    uint32_t distance;
    uint32_t margin;
};

/*
 * Extract a descriptor from an RGB24 crop. Stride is measured in bytes and the
 * caller provides width * 3 readable bytes on each row. Input and output buffers
 * must be disjoint. Return one on success or zero for invalid arguments.
 */
int ts_extract(const uint8_t *rgb, unsigned width, unsigned height, unsigned stride,
               uint8_t features[TS_FEATURE_COUNT]);

/*
 * A rejected result has ID TS_REJECT_ID. When candidates are available, distance
 * is the best weighted distance and margin compares it with the nearest distinct
 * class. UINT32_MAX indicates no candidate for distance or no second class for
 * margin. ID TS_REJECT_ID is reserved and skipped in templates.
 */
struct ts_result ts_classify_features(const uint8_t features[TS_FEATURE_COUNT],
                                      const struct ts_template *templates, unsigned count);

#endif
