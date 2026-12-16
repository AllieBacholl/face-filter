#include "traffic_sign.h"

#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <limits.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define DEFAULT_REFERENCES "display/Signs/numbered_hex_half_sized_reduce_num"
#define MAX_LABEL 64u

enum image_format { PPM, RGB332, HEX332 };

struct image {
    uint8_t *pixels;
    unsigned width, height;
};

struct rectangle { unsigned x, y, width, height; };

struct gallery {
    struct ts_template *templates;
    unsigned count, classes;
    char names[TS_REJECT_ID][MAX_LABEL];
};

struct match {
    struct rectangle where;
    struct ts_result result;
};

static void usage(FILE *stream, const char *program)
{
    fprintf(stream, "Usage: %s [--references DIR] [--crop X,Y,WIDTH,HEIGHT | --scan]\n"
                    "       [--rgb332 WIDTHxHEIGHT | --hex332 WIDTHxHEIGHT] IMAGE\n", program);
}

static bool read_number(const char **cursor, unsigned *value)
{
    if (!isdigit((unsigned char)**cursor))
        return false;

    char *end;
    errno = 0;
    unsigned long number = strtoul(*cursor, &end, 10);
    if (errno || number > UINT_MAX)
        return false;
    *value = (unsigned)number;
    *cursor = end;
    return true;
}

static bool parse_numbers(const char *arg, char separator, unsigned *values, unsigned count)
{
    for (unsigned i = 0; i < count; ++i) {
        if (!read_number(&arg, &values[i]))
            return false;
        if (i + 1 == count)
            return *arg == '\0';
        if (*arg++ != separator)
            return false;
    }
    return false;
}

static bool valid_size(unsigned width, unsigned height)
{
    return width && height && width <= TS_MAX_IMAGE_SIDE && height <= TS_MAX_IMAGE_SIDE;
}

static bool read_token(FILE *source, char token[32])
{
    int ch;
    do {
        ch = fgetc(source);
        if (ch == '#') {
            do { ch = fgetc(source); } while (ch != '\n' && ch != EOF);
        }
    } while (isspace(ch));
    if (ch == EOF)
        return false;

    size_t len = 0;
    do {
        if (len + 1 == 32)
            return false;
        token[len++] = (char)ch;
        ch = fgetc(source);
    } while (ch != EOF && !isspace(ch));
    token[len] = '\0';
    if (ch == '\r') {
        int next = fgetc(source);
        if (next != '\n' && next != EOF)
            ungetc(next, source);
    }
    return true;
}

static bool read_decimal_token(FILE *source, unsigned *value)
{
    char token[32];
    return read_token(source, token) && parse_numbers(token, '\0', value, 1);
}

static bool read_rgb332(FILE *source, enum image_format format, int *byte)
{
    if (format == RGB332) {
        *byte = fgetc(source);
        return *byte != EOF;
    }

    int ch;
    do { ch = fgetc(source); } while (isspace(ch));
    if (!isxdigit(ch))
        return false;

    char token[3] = {(char)ch, '\0', '\0'};
    ch = fgetc(source);
    if (isxdigit(ch)) {
        token[1] = (char)ch;
        ch = fgetc(source);
    }
    if (ch != EOF && !isspace(ch))
        return false;
    *byte = (int)strtoul(token, NULL, 16);
    return true;
}

static bool load_image(const char *path, enum image_format format,
                       unsigned width, unsigned height, struct image *image)
{
    FILE *source = fopen(path, "rb");
    if (!source) {
        perror(path);
        return false;
    }

    unsigned max_sample = 255;
    bool ok = true;
    if (format == PPM) {
        char magic[32];
        ok = read_token(source, magic) && !strcmp(magic, "P6") &&
             read_decimal_token(source, &width) && read_decimal_token(source, &height) &&
             read_decimal_token(source, &max_sample) && max_sample && max_sample <= 255;
    }
    if (!ok || !valid_size(width, height)) {
        fprintf(stderr, "%s: invalid image format or dimensions\n", path);
        fclose(source);
        return false;
    }

    size_t pixels_count = (size_t)width * height;
    uint8_t *pixels = malloc(pixels_count * 3u);
    if (!pixels) {
        perror("image buffer");
        fclose(source);
        return false;
    }

    if (format == PPM) {
        ok = fread(pixels, 3, pixels_count, source) == pixels_count;
        if (ok && max_sample != 255) {
            for (size_t i = 0; i < pixels_count * 3u; ++i) {
                if (pixels[i] > max_sample) {
                    ok = false;
                    break;
                }
                pixels[i] = (uint8_t)(pixels[i] * 255u / max_sample);
            }
        }
    } else {
        for (size_t i = 0; i < pixels_count; ++i) {
            int byte;
            if (!read_rgb332(source, format, &byte)) {
                ok = false;
                break;
            }
            pixels[i * 3u]     = (uint8_t)(((byte >> 5) & 7) * 255 / 7);
            pixels[i * 3u + 1] = (uint8_t)(((byte >> 2) & 7) * 255 / 7);
            pixels[i * 3u + 2] = (uint8_t)((byte & 3) * 85);
        }
        if (ok) {
            int next;
            do { next = fgetc(source); } while (format == HEX332 && isspace(next));
            ok = next == EOF;
        }
    }
    ok = ok && !ferror(source);
    fclose(source);
    if (!ok) {
        fprintf(stderr, "%s: invalid or incomplete pixel data\n", path);
        free(pixels);
        return false;
    }

    *image = (struct image){pixels, width, height};
    return true;
}

static bool reference_name(const char *filename, unsigned *id, char label[MAX_LABEL],
                           enum image_format *format)
{
    const char *name = filename;
    if (!read_number(&name, id) || *id >= TS_REJECT_ID || *name != '-')
        return false;
    ++name;
    const char *suffix = strrchr(name, '.');
    if (!suffix || suffix == name || (size_t)(suffix - name) >= MAX_LABEL)
        return false;

    if (!strcmp(suffix, ".ppm"))
        *format = PPM;
    else if (!strcmp(suffix, ".txt"))
        *format = HEX332;
    else
        return false;

    for (const char *ch = name; ch < suffix; ++ch) {
        if (!isalnum((unsigned char)*ch) && *ch != '-' && *ch != '_')
            return false;
    }
    memcpy(label, name, (size_t)(suffix - name));
    label[suffix - name] = '\0';
    return true;
}

static bool load_gallery(const char *path, struct gallery *gallery)
{
    DIR *directory = opendir(path);
    if (!directory) {
        perror(path);
        return false;
    }

    bool ok = true;
    while (ok) {
        errno = 0;
        struct dirent *entry = readdir(directory);
        if (!entry) {
            ok = !errno;
            break;
        }

        unsigned id;
        char label[MAX_LABEL];
        enum image_format format;
        if (!reference_name(entry->d_name, &id, label, &format))
            continue;
        if (gallery->count == TS_MAX_TEMPLATES ||
            (*gallery->names[id] && strcmp(gallery->names[id], label))) {
            fprintf(stderr, "%s: too many references or conflicting labels for ID %u\n", path, id);
            ok = false;
            break;
        }

        size_t n = strlen(path) + strlen(entry->d_name) + 2u;
        char *filename = malloc(n);
        if (!filename) {
            perror("reference path");
            ok = false;
            break;
        }
        snprintf(filename, n, "%s/%s", path, entry->d_name);
        struct image reference;
        ok = load_image(filename, format, 320, 240, &reference);
        free(filename);
        if (!ok)
            break;

        struct ts_template *pattern = &gallery->templates[gallery->count];
        pattern->id = (uint8_t)id;
        ok = ts_extract(reference.pixels, reference.width, reference.height,
                        reference.width * 3u, pattern->features);
        free(reference.pixels);
        if (!ok)
            break;

        if (!*gallery->names[id]) {
            strcpy(gallery->names[id], label);
            ++gallery->classes;
        }
        ++gallery->count;
    }

    closedir(directory);
    if (ok && gallery->classes < 2)
        fprintf(stderr, "%s: at least two numbered reference classes are required\n", path);
    return ok && gallery->classes >= 2;
}

static struct match classify_crop(const struct image *image, const struct gallery *gallery,
                                  struct rectangle crop)
{
    struct match match = {crop, {TS_REJECT_ID, UINT32_MAX, 0}};
    const uint8_t *first = image->pixels + ((size_t)crop.y * image->width + crop.x) * 3u;
    uint8_t features[TS_FEATURE_COUNT];
    if (ts_extract(first, crop.width, crop.height, image->width * 3u, features))
        match.result = ts_classify_features(features, gallery->templates, gallery->count);
    return match;
}

static unsigned minimum(unsigned a, unsigned b) { return a < b ? a : b; }

static struct match scan_image(const struct image *image, const struct gallery *gallery,
                               struct match best)
{
    unsigned limit = minimum(image->width, image->height);
    unsigned side = limit / 8u > 24u ? limit / 8u : 24u;
    while (side <= limit) {
        unsigned step = side / 8u;
        unsigned last_x = image->width - side;
        unsigned last_y = image->height - side;
        for (unsigned y = 0;; y = minimum(y + step, last_y)) {
            for (unsigned x = 0;; x = minimum(x + step, last_x)) {
                struct match candidate = classify_crop(image, gallery, (struct rectangle){x, y, side, side});
                if (candidate.result.id != TS_REJECT_ID &&
                    (best.result.id == TS_REJECT_ID || candidate.result.distance < best.result.distance))
                    best = candidate;
                if (x == last_x) break;
            }
            if (y == last_y) break;
        }
        if (side == limit) break;
        side = minimum(side + side / 2u, limit);
    }
    return best;
}

int main(int argc, char **argv)
{
    struct rectangle crop = {0, 0, 0, 0};
    bool scan = false, explicit_crop = false;
    enum image_format format = PPM;
    unsigned size[2] = {0, 0};
    const char *references = DEFAULT_REFERENCES;
    const char *input = NULL;

    for (int i = 1; i < argc; ++i) {
        const char *arg = argv[i];
        if (!strcmp(arg, "--help")) { usage(stdout, argv[0]); return 0; }
        if (!strcmp(arg, "--references") && i + 1 < argc) {
            references = argv[++i];
        } else if (!strcmp(arg, "--scan")) {
            scan = true;
        } else if (!strcmp(arg, "--crop") && i + 1 < argc) {
            unsigned values[4];
            if (!parse_numbers(argv[++i], ',', values, 4)) goto bad_options;
            crop = (struct rectangle){values[0], values[1], values[2], values[3]};
            explicit_crop = true;
        } else if ((!strcmp(arg, "--rgb332") || !strcmp(arg, "--hex332")) && i + 1 < argc) {
            format = !strcmp(arg, "--rgb332") ? RGB332 : HEX332;
            if (!parse_numbers(argv[++i], 'x', size, 2)) goto bad_options;
        } else if (arg[0] != '-' && !input) {
            input = arg;
        } else {
            goto bad_options;
        }
    }
    if (!input || (scan && explicit_crop)) goto bad_options;

    struct image image;
    if (!load_image(input, format, size[0], size[1], &image)) return 2;
    if (!explicit_crop) crop = (struct rectangle){0, 0, image.width, image.height};
    if (!crop.width || !crop.height || crop.x >= image.width || crop.y >= image.height ||
        crop.width > image.width - crop.x || crop.height > image.height - crop.y) {
        fprintf(stderr, "crop lies outside the image\n");
        free(image.pixels);
        return 2;
    }

    struct gallery gallery = {0};
    gallery.templates = calloc(TS_MAX_TEMPLATES, sizeof(*gallery.templates));
    if (!gallery.templates) perror("reference gallery");
    if (!gallery.templates || !load_gallery(references, &gallery)) {
        free(gallery.templates);
        free(image.pixels);
        return 2;
    }

    struct match match = classify_crop(&image, &gallery, crop);
    if (scan) match = scan_image(&image, &gallery, match);
    free(gallery.templates);
    free(image.pixels);

    if (match.result.id == TS_REJECT_ID) {
        puts("unknown");
        return 1;
    }
    printf("id=%u label=%s distance=%lu margin=%lu x=%u y=%u width=%u height=%u\n",
           (unsigned)match.result.id, gallery.names[match.result.id],
           (unsigned long)match.result.distance, (unsigned long)match.result.margin,
           match.where.x, match.where.y, match.where.width, match.where.height);
    return 0;

bad_options:
    usage(stderr, argv[0]);
    return 2;
}
