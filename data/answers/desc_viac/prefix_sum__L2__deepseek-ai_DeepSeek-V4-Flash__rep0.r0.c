#include <math.h>

void prefix_sum(long n, const long *a, long *out) {
    if (n == 0) return;
    
    // Handle first element explicitly to avoid initializing accumulator
    out[0] = a[0];
    
    // Accumulate for the rest
    for (long i = 1; i < n; ++i) {
        out[i] = out[i-1] + a[i];
    }
}
