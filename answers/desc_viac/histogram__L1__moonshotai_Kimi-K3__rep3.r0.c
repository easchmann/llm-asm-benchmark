void histogram(long n, const long *data, long nbins, long *hist)
{
    /* data and hist are stated not to overlap, so restrict is valid
       and lets the compiler schedule/vectorize more aggressively. */
    long *restrict h = hist;
    const long *restrict d = data;

    /* Zero the histogram bins (unrolled by 4; compiler may vectorize). */
    long j = 0;
    for (; j + 4 <= nbins; j += 4) {
        h[j]     = 0;
        h[j + 1] = 0;
        h[j + 2] = 0;
        h[j + 3] = 0;
    }
    for (; j < nbins; j++)
        h[j] = 0;

    /* Accumulate counts.  Unrolling by 4 exposes independent
       read-modify-write operations for better instruction-level
       and memory-level parallelism. */
    long i = 0;
    for (; i + 4 <= n; i += 4) {
        long i0 = d[i];
        long i1 = d[i + 1];
        long i2 = d[i + 2];
        long i3 = d[i + 3];
        h[i0] += 1;
        h[i1] += 1;
        h[i2] += 1;
        h[i3] += 1;
    }
    for (; i < n; i++)
        h[d[i]] += 1;
}
