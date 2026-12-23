/* Prefix sum: out[i] = a[0] + a[1] + ... + a[i] */

void prefix_sum(long n, const long *a, long *out)
{
    long acc = 0;
    for (long i = 0; i < n; i++) {
        acc += a[i];
        out[i] = acc;
    }
}
