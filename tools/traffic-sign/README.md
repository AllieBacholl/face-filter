# Traffic-sign recognition

This C99 command-line program compares a still image with a labeled reference gallery. It reports the best sign, its numeric ID, a match distance, and a bounding box. Ambiguous, low-contrast, and distant matches return `unknown`.

## Build and run

From the repository root, build the program with a POSIX C compiler.

```sh
make -C tools/traffic-sign
tools/traffic-sign/traffic-sign --hex332 320x240 \
    display/Signs/numbered_hex_half_sized_reduce_num/00-stop.txt
```

Omit the format option for a binary PPM (`P6`) image. `--rgb332 WIDTHxHEIGHT` accepts packed RGB332 bytes and `--hex332 WIDTHxHEIGHT` accepts one ASCII hex byte per pixel, ordered left to right and top to bottom. Images up to 4096 pixels on each side are supported.

```sh
tools/traffic-sign/traffic-sign --crop 150,80,100,100 snapshot.ppm
tools/traffic-sign/traffic-sign --scan snapshot.ppm
```

The default classifier treats the whole image as a sign crop. `--crop` selects a rectangle using zero-based coordinates. `--scan` searches square windows at several sizes and returns the strongest accepted match for one sign.

The default reference gallery is [`display/Signs/numbered_hex_half_sized_reduce_num`](../../display/Signs/numbered_hex_half_sized_reduce_num). Its filenames supply the IDs and labels. For a custom gallery, pass `--references DIR` and provide at least two different IDs using `ID-label.ppm` or `ID-label.txt`. Text references are 320 × 240 RGB332. IDs range from 0 through 254.

An accepted match exits with status 0, `unknown` exits with status 1, and input or usage errors exit with status 2. The C core in `traffic_sign.c` exposes a crop classifier for callers with RGB24 buffers. The command-line wrapper runs on a host, and the matching thresholds are intended for still-image experiments with the supplied examples.
