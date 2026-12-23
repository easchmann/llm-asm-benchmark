#include <stddef.h>

void prefix_sum(long n, const long *a, long *out)
{
    long s = 0;
    long i = 0;

    /* Main loop with naive sequential accumulation.
       The running sum creates a serial dependence chain, but the
       loads a[i + k] can be issued ahead since they do not depend
       on s; gcc will typically keep them pipelined. */
    if (n >= 4) {
        for (; i <= n - 4; i += 4) {
            s += a[i];
            out[i] = s;
            s += a[i + 1];
            out[i + 1] = s;
            s += a[i + 2];
            out[i + 2] = s;
            s += a[i + 3];
            out[i + 3] = s;
        }
    }

    for (; i < n; i++) {
        s += a[i];
        out[i] = s;
    }
}
