CFLAGS ?= -O2 -std=c99 -Wall -Wextra -Wpedantic

traffic-sign: main.c traffic_sign.c traffic_sign.h
	$(CC) $(CPPFLAGS) $(CFLAGS) $(LDFLAGS) -o $@ main.c traffic_sign.c $(LDLIBS)

.PHONY: clean
clean:
	$(RM) traffic-sign
