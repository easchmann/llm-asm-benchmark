void prefix_sum(long n, const long *a, long *out)
{
    /* Accumulate in an unsigned long so that any overflow wraps
       around with well-defined behavior (identical machine code) */
    unsigned long sum = 0;
    for (long i = 0; i < n; ++i) {
        sum += (unsigned long)a[i];
        out[i] = (long)sum;
    }
}
