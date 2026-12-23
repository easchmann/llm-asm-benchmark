void prefix_sum(long n, const long *a, long *out)
{
    long s = 0;
    long i = 0;

    /* Process 4 elements per iteration. Each block computes its running
       sums from the running total `s` of all preceding elements. The
       unrolling breaks the single long dependency chain into shorter
       segments and lets the compiler overlap loads and stores across
       the block. Semantics are identical to the straightforward loop. */
    for (; i + 4 <= n; i += 4) {
        long s0 = s + a[i];
        long s1 = s0 + a[i + 1];
        long s2 = s1 + a[i + 2];
        long s3 = s2 + a[i + 3];

        out[i]     = s0;
        out[i + 1] = s1;
        out[i + 2] = s2;
        out[i + 3] = s3;

        s = s3;
    }

    /* Tail: handle the remaining 0..3 elements. */
    for (; i < n; ++i) {
        s += a[i];
        out[i] = s;
    }
}
