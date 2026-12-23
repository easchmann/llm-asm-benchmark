#include <math.h>

void popcount(long n, const unsigned long *a, long *counts) {
    // Use the built-in popcount instruction via __builtin_popcountl
    // This is portable C11 and GCC will generate the POPCNT instruction when available.
    // It is not SIMD intrinsics or inline assembly.
    for (long i = 0; i < n; i++) {
        counts[i] = (long)__builtin_popcountl(a[i]);
    }
}
