#include "traffic_sign.h"

#include <stddef.h>

enum {
    SHAPE_SIDE = 12,
    COLOR_SIDE = 6,
    SAMPLES_PER_SHAPE_CELL = 4,
    SAMPLE_SIDE = SHAPE_SIDE * SAMPLES_PER_SHAPE_CELL,
    SHAPE_COUNT = SHAPE_SIDE * SHAPE_SIDE,
    COLOR_COUNT = COLOR_SIDE * COLOR_SIDE,
    CONTRAST_NORMALIZE_AT = 32,
    MIN_CONTRAST = 12,
    MAX_MATCH_DISTANCE = 8500,
    MIN_CLASS_MARGIN = 320
};

/* Sample the center of each equally sized interval, including for small crops. */
static void sample_offsets(unsigned extent, unsigned byte_step, uint32_t offsets[SAMPLE_SIDE])
{
    uint32_t offset = 0;
    unsigned remainder = extent;
    for (unsigned sample = 0; sample < SAMPLE_SIDE; ++sample) {
        /* At most 86 pixels per interval and less than 2^28 bytes over the crop. */
        unsigned quantum = (SAMPLE_SIDE * 2u) << 6;
        uint32_t byte_advance = (uint32_t)byte_step << 6;
        for (; quantum >= SAMPLE_SIDE * 2u; quantum >>= 1, byte_advance >>= 1) {
            if (remainder >= quantum) {
                remainder -= quantum;
                offset += byte_advance;
            }
        }
        offsets[sample] = offset;
        remainder += extent + extent;
    }
}

/* Compute floor(256 * value / (range + 1)) with eight bounded shift/subtract steps. */
static unsigned contrast_scale(unsigned value, unsigned range)
{
    unsigned remainder = value << 8;
    unsigned divisor = (range + 1u) << 7;
    unsigned scaled = 0;
    for (unsigned bit = 128; bit != 0u; bit >>= 1) {
        if (remainder >= divisor) {
            remainder -= divisor;
            scaled |= bit;
        }
        divisor >>= 1;
    }
    return scaled;
}

int ts_extract(const uint8_t *rgb, unsigned width, unsigned height, unsigned stride,
               uint8_t features[TS_FEATURE_COUNT])
{
    if (rgb == NULL || features == NULL || width == 0u || height == 0u ||
        width > TS_MAX_IMAGE_SIDE || height > TS_MAX_IMAGE_SIDE ||
        stride < width + width + width || stride > TS_MAX_STRIDE) {
        return 0;
    }

    uint32_t x_offsets[SAMPLE_SIDE];
    uint32_t y_offsets[SAMPLE_SIDE];
    sample_offsets(width, 3u, x_offsets);
    sample_offsets(height, stride, y_offsets);

    unsigned gray_min = 255u;
    unsigned gray_max = 0u;
    unsigned color_index = 0u;
    uint8_t *first_shape_row = features;

    for (unsigned color_y = 0; color_y < COLOR_SIDE; ++color_y) {
        for (unsigned color_x = 0; color_x < COLOR_SIDE; ++color_x) {
            unsigned red_green_sum = 0u;
            unsigned blue_green_sum = 0u;
            uint8_t *shape_feature = first_shape_row + (color_x << 1);

            for (unsigned sub_y = 0; sub_y < 2u; ++sub_y) {
                unsigned shape_y = (color_y << 1) + sub_y;
                unsigned sample_y = shape_y << 2;

                for (unsigned sub_x = 0; sub_x < 2u; ++sub_x) {
                    unsigned shape_x = (color_x << 1) + sub_x;
                    unsigned sample_x = shape_x << 2;
                    unsigned gray_sum = 0u;

                    for (unsigned dy = 0; dy < SAMPLES_PER_SHAPE_CELL; ++dy) {
                        const uint8_t *row = rgb + y_offsets[sample_y + dy];
                        for (unsigned dx = 0; dx < SAMPLES_PER_SHAPE_CELL; ++dx) {
                            const uint8_t *pixel = row + x_offsets[sample_x + dx];
                            unsigned red = pixel[0];
                            unsigned green = pixel[1];
                            unsigned blue = pixel[2];
                            gray_sum += red + green + green + blue;
                            red_green_sum += red + 255u - green;
                            blue_green_sum += blue + 255u - green;
                        }
                    }

                    /* Sixteen samples, each with four units of luminance weight. */
                    unsigned gray = gray_sum >> 6;
                    shape_feature[sub_x] = (uint8_t)gray;
                    if (gray < gray_min)
                        gray_min = gray;
                    if (gray > gray_max)
                        gray_max = gray;
                }
                shape_feature += SHAPE_SIDE;
            }

            /* Each color cell averages 64 signed differences biased into [0, 510]. */
            features[SHAPE_COUNT + color_index] = (uint8_t)(red_green_sum >> 7);
            features[SHAPE_COUNT + COLOR_COUNT + color_index] = (uint8_t)(blue_green_sum >> 7);
            ++color_index;
        }
        first_shape_row += SHAPE_SIDE * 2u;
    }

    unsigned contrast = gray_max - gray_min;
    if (contrast >= CONTRAST_NORMALIZE_AT) {
        for (unsigned index = 0; index < SHAPE_COUNT; ++index) {
            unsigned gray = features[index];
            unsigned normalized = contrast_scale(gray - gray_min, contrast);
            features[index] = (uint8_t)((gray + normalized) >> 1);
        }
    }
    return 1;
}

static uint32_t descriptor_distance(const uint8_t *first, const uint8_t *second)
{
    uint32_t distance = 0u;
    for (unsigned index = 0; index < TS_FEATURE_COUNT; ++index) {
        unsigned a = first[index];
        unsigned b = second[index];
        unsigned difference = (a >= b) ? a - b : b - a;
        distance += (index < SHAPE_COUNT) ? difference : difference + difference;
    }
    return distance;
}

static int distinct_shape(const uint8_t *features)
{
    unsigned gray_min = features[0];
    unsigned gray_max = gray_min;
    for (unsigned index = 1; index < SHAPE_COUNT; ++index) {
        unsigned gray = features[index];
        if (gray < gray_min)
            gray_min = gray;
        if (gray > gray_max)
            gray_max = gray;
    }
    return gray_max - gray_min >= MIN_CONTRAST;
}

struct ts_result ts_classify_features(const uint8_t features[TS_FEATURE_COUNT],
                                      const struct ts_template *templates, unsigned count)
{
    struct ts_result result = {TS_REJECT_ID, UINT32_MAX, 0u};
    if (features == NULL || templates == NULL || count == 0u || count > TS_MAX_TEMPLATES ||
        !distinct_shape(features)) {
        return result;
    }

    uint32_t alternate_distance = UINT32_MAX;
    uint8_t best_id = TS_REJECT_ID;
    for (; count != 0u; --count, ++templates) {
        if (templates->id == TS_REJECT_ID)
            continue;

        uint32_t distance = descriptor_distance(features, templates->features);
        if (distance < result.distance) {
            if (templates->id != best_id)
                alternate_distance = result.distance;
            result.distance = distance;
            best_id = templates->id;
        } else if (templates->id != best_id && distance < alternate_distance) {
            alternate_distance = distance;
        }
    }

    if (best_id != TS_REJECT_ID) {
        result.margin = (alternate_distance == UINT32_MAX) ? UINT32_MAX : alternate_distance - result.distance;
        if (result.distance <= MAX_MATCH_DISTANCE && result.margin >= MIN_CLASS_MARGIN &&
            result.margin >= (result.distance >> 4)) {
            result.id = best_id;
        }
    }
    return result;
}
