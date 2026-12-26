/* prefix_sum - inclusive (running) prefix sum of an array of 64-bit longs.
 *
 *   out[i] == a[0] + a[1] + ... + a[i]
 *
 * The main loop consumes four elements per iteration and only updates the
 * running total once per four elements. This shortens the dependency chain on
 * the running total to one add per four elements instead of one add per
 * element, letting the four loads, the stores and the partial sums run
 * independently and overlap the load/store latency. The final several
 * elements are handled by a plain scalar loop with the same semantics.
 */

void prefix_sum(long n, const long *a, long *out)
{
    long base = 0;      /* sum of a[0 .. i-1] */
    long i = 0;

    /* 4-element blocks */
    while (n - i >= 4) {
        long x0 = a[i];
        long x1 = a[i + 1];
        long x2 = a[i + 2];
        long x3 = a[i + 3];

        long t01   = x0 + x1;      /* a[i]     .. a[i+1] */
        long t012  = t01 + x2;     /* a[i]     .. a[i+2] */
        long t0123 = t012 + x3;    /* a[i]     .. a[i+3] */

        long o3 = base + t0123;    /* out[i+3] and next base */

        out[i]     = base + x0;
        out[i + 1] = base + t01;
        out[i + 2] = base + t012;
        out[i + 3] = o3;

        base = o3;
        i += 4;
    }

    /* tail (0..3 remaining elements, or all elements when n < 4) */
    for (; i < n; ++i) {
        base += a[i];
        out[i] = base;
    }
}
