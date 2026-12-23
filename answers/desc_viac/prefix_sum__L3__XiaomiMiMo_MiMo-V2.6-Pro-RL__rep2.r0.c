/* prefix_sum — inclusive scan of a 64-bit signed integer array. */

void prefix_sum(long n, const long *a, long *out)
{
    long acc = 0;

    for (long i = 0; i < n; ++i) {
        acc += a[i];
        out[i] = acc;
    }
}
