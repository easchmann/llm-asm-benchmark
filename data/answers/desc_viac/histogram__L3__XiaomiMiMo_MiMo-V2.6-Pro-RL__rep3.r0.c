/*
 * histogram - count how often each value from 0..nbins-1 occurs in data.
 *
 *   hist[b] = |{ i in [0,n) : data[i] == b }|   for b in [0, nbins)
 *
 * Plain C11, no external dependencies.
 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    long i;

    /* ---- 1. clear the output histogram ------------------------- */
    for (i = 0; i < nbins; ++i) {
        hist[i] = 0;
    }

    /* ---- 2. counting loop -------------------------------------- */
    {
        const long *p        = data;
        const long *head_end = data + (n & ~7L); /* first n - (n%8) elements */
        const long *end      = data + n;

        /* Process 8 elements per iteration: the eight loads are
         * independent of each other and the eight counters are
         * independent of each other, so the core can keep many
         * load/modify/store operations in flight at once. */
        while (p != head_end) {
            long a = p[0];
            long b = p[1];
            long c = p[2];
            long d = p[3];
            long e = p[4];
            long f = p[5];
            long g = p[6];
            long h = p[7];

            hist[a] += 1;
            hist[b] += 1;
            hist[c] += 1;
            hist[d] += 1;
            hist[e] += 1;
            hist[f] += 1;
            hist[g] += 1;
            hist[h] += 1;

            p += 8;
        }

        /* remainder (n % 8 elements) */
        while (p != end) {
            hist[*p] += 1;
            ++p;
        }
    }
}
