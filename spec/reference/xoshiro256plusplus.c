/* Written in 2019 by David Blackman and Sebastiano Vigna (vigna@acm.org).
 * SplitMix64 written in 2015 by Sebastiano Vigna.
 *
 * To the extent possible under law, the author has dedicated all copyright
 * and related and neighboring rights to this software to the public domain
 * worldwide.
 *
 * Permission to use, copy, modify, and/or distribute this software for any
 * purpose with or without fee is hereby granted.
 * THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
 * WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
 * MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
 * ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
 * WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
 * ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR
 * IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
 *
 * xoshiro256++ 1.0: https://prng.di.unimi.it/xoshiro256plusplus.c
 * SplitMix64: https://prng.di.unimi.it/splitmix64.c
 * Retrieved 2026-11-02. Only next, jump, and long_jump are needed here;
 * upstream's additional arbitrary-jump helpers are intentionally omitted.
 * The algorithm bodies are preserved; the CLI and pointer-based SplitMix64
 * state are local adaptations.
 */

#include <ctype.h>
#include <errno.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint64_t s[4];

static inline uint64_t rotl(const uint64_t x, int k) {
    return (x << k) | (x >> (64 - k));
}

static uint64_t next(void) {
    const uint64_t result = rotl(s[0] + s[3], 23) + s[0];
    const uint64_t t = s[1] << 17;

    s[2] ^= s[0];
    s[3] ^= s[1];
    s[1] ^= s[2];
    s[0] ^= s[3];

    s[2] ^= t;
    s[3] = rotl(s[3], 45);

    return result;
}

static void jump(void) {
    static const uint64_t JUMP[] = {
        UINT64_C(0x180ec6d33cfd0aba), UINT64_C(0xd5a61266f0c9392c),
        UINT64_C(0xa9582618e03fc9aa), UINT64_C(0x39abdc4529b1661c)
    };
    uint64_t s0 = 0;
    uint64_t s1 = 0;
    uint64_t s2 = 0;
    uint64_t s3 = 0;
    for (size_t i = 0; i < sizeof JUMP / sizeof *JUMP; i++)
        for (int b = 0; b < 64; b++) {
            if (JUMP[i] & UINT64_C(1) << b) {
                s0 ^= s[0];
                s1 ^= s[1];
                s2 ^= s[2];
                s3 ^= s[3];
            }
            next();
        }

    s[0] = s0;
    s[1] = s1;
    s[2] = s2;
    s[3] = s3;
}

static void long_jump(void) {
    static const uint64_t LONG_JUMP[] = {
        UINT64_C(0x76e15d3efefdcbbf), UINT64_C(0xc5004e441c522fb3),
        UINT64_C(0x77710069854ee241), UINT64_C(0x39109bb02acbe635)
    };
    uint64_t s0 = 0;
    uint64_t s1 = 0;
    uint64_t s2 = 0;
    uint64_t s3 = 0;
    for (size_t i = 0; i < sizeof LONG_JUMP / sizeof *LONG_JUMP; i++)
        for (int b = 0; b < 64; b++) {
            if (LONG_JUMP[i] & UINT64_C(1) << b) {
                s0 ^= s[0];
                s1 ^= s[1];
                s2 ^= s[2];
                s3 ^= s[3];
            }
            next();
        }

    s[0] = s0;
    s[1] = s1;
    s[2] = s2;
    s[3] = s3;
}

static uint64_t splitmix64(uint64_t *x) {
    uint64_t z = (*x += UINT64_C(0x9e3779b97f4a7c15));
    z = (z ^ (z >> 30)) * UINT64_C(0xbf58476d1ce4e5b9);
    z = (z ^ (z >> 27)) * UINT64_C(0x94d049bb133111eb);
    return z ^ (z >> 31);
}

/* CLI words/seeds are hexadecimal, counts are decimal. No implicit truncation. */
static uint64_t parse_u64(const char *text, int base) {
    char *end;
    errno = 0;
    uintmax_t value = strtoumax(text, &end, base);
    if (errno || end == text || *end || text[0] == '-' ||
        text[0] == '+' || isspace((unsigned char)text[0]) || value > UINT64_MAX) {
        fprintf(stderr, "Invalid unsigned 64-bit integer: %s\n", text);
        exit(EXIT_FAILURE);
    }
    return (uint64_t)value;
}

static void print_state(void) {
    for (int i = 0; i < 4; i++)
        printf("%016" PRIx64 "\n", s[i]);
}

int main(int argc, char **argv) {
    if (argc == 3 && strcmp(argv[1], "seed") == 0) {
        uint64_t seed = parse_u64(argv[2], 16);
        for (int i = 0; i < 4; i++)
            s[i] = splitmix64(&seed);
        print_state();
    } else if (argc == 7 &&
               (strcmp(argv[1], "next") == 0 || strcmp(argv[1], "jump") == 0 ||
                strcmp(argv[1], "long_jump") == 0)) {
        uint64_t count = parse_u64(argv[2], 10);
        for (int i = 0; i < 4; i++)
            s[i] = parse_u64(argv[i + 3], 16);
        if (!(s[0] | s[1] | s[2] | s[3])) {
            fputs("State must not be all zero\n", stderr);
            return EXIT_FAILURE;
        }
        if (strcmp(argv[1], "jump") == 0) {
            jump();
            print_state();
        } else if (strcmp(argv[1], "long_jump") == 0) {
            long_jump();
            print_state();
        }
        for (uint64_t i = 0; i < count; i++)
            printf("%016" PRIx64 "\n", next());
    } else {
        fprintf(stderr, "Usage: %s seed HEX_SEED\n"
                "       %s next|jump|long_jump COUNT HEX_S0 HEX_S1 HEX_S2 HEX_S3\n",
                argv[0], argv[0]);
        return EXIT_FAILURE;
    }
    return fflush(stdout) == 0 ? EXIT_SUCCESS : EXIT_FAILURE;
}
