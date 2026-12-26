#include <math.h>

void prefix_sum(long n, const long *a, long *out) {
    long running = 0;
    for (long i = 0; i < n; ++i) {
        running += a[i];
        out[i] = running;
    }
}
