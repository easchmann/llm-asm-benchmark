```c
#include <math.h>

void prefix_sum(long n, const long *a, long *out) {
    long sum = 0;
    for (long i = 0; i < n; ++i) {
        sum += a[i];
        out[i] = sum;
    }
}
