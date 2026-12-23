/*
 * histogram.c
 *
 *   void histogram(long n, const long *data, long nbins, long *hist)
 *
 * Counts how often each value in [0, nbins-1] occurs in data[0..n-1] and puts
 * the count for value b in hist[b].  The caller guarantees:
 *   n >= 1, nbins >= 1, 0 <= data[i] <= nbins-1, hist is write only and the
 *   two arrays do not overlap.
 *
 * Plain C11 only: no inline assembly, no intrinsics, no standard library
 * calls.  All speed comes from ordinary scalar code that gcc optimizes.
 *
 * The counting is done in one of three ways:
 *   1. Few bins  -> several partial histograms live in one small local
 *      buffer, one interleaved stream of input values per partial
 *      histogram, and they are merged at the end.  This removes the
 *      load/add/store dependency chains that otherwise dominate when many
 *      input values fall into the same bin.
 *   2. Many bins but data made of long runs of equal values -> a run-length
 *      accumulator: one load per element, one store per run.
 *   3. Otherwise  -> a plain branch-free counting loop, unrolled by 8.
 */

#define TILE_BINS 256L   /* max number of bins handled by the tiled path */
#define TILE_MAX  8L     /* max partial histograms (rows) in the buffer  */

static void clear_bins(long nbins, long *hist)
{
    long i = 0;

    for (; i + 3 < nbins; i += 4) {
        hist[i]     = 0;
        hist[i + 1] = 0;
        hist[i + 2] = 0;
        hist[i + 3] = 0;
    }
    for (; i < nbins; ++i)
        hist[i] = 0;
}

/* Branch-free accumulations of distinct elements (unrolled to give the
 * out-of-order engine several independent memory chains). */
static void count_plain(long n, const long * restrict data,
                        long * restrict hist)
{
    long i = 0;

    for (; i + 7 < n; i += 8) {
        long a = data[i],     b = data[i + 1], c = data[i + 2], d = data[i + 3];
        long e = data[i + 4], f = data[i + 5], g = data[i + 6], h = data[i + 7];

        hist[a]++; hist[b]++; hist[c]++; hist[d]++;
        hist[e]++; hist[f]++; hist[g]++; hist[h]++;
    }
    for (; i < n; ++i)
        hist[data[i]]++;
}

/* Data consisting of long runs of equal values: one store per run. */
static void count_runs(long n, const long * restrict data, long * restrict hist)
{
    long last = data[0];
    long cnt  = 1;
    long i;

    for (i = 1; i < n; ++i) {
        long v = data[i];
        if (v == last) {
            ++cnt;
        } else {
            hist[last] += cnt;
            last = v;
            cnt  = 1;
        }
    }
    hist[last] += cnt;
}

/* ntiles (a power of two) disjoint partial histograms in one buffer. */
static void count_tiled(long n, const long * restrict data, long nbins,
                        long ntiles, long * restrict hist)
{
    long state[TILE_MAX * TILE_BINS];   /* 16 KiB, ntiles*nbins entries used */
    long i, b, t;

    for (t = 0; t < ntiles; ++t) {
        long *row = state + t * TILE_BINS;
        for (b = 0; b < nbins; ++b)
            row[b] = 0;
    }

    for (i = 0; i < n; ++i) {
        t = i & (ntiles - 1);            /* rotate the partial histogram */
        state[t * TILE_BINS + data[i]]++;
    }

    for (t = 0; t < ntiles; ++t) {
        const long *row = state + t * TILE_BINS;
        for (b = 0; b < nbins; ++b)
            hist[b] += row[b];
    }
}

void histogram(long n, const long *data, long nbins, long *hist)
{
    clear_bins(nbins, hist);             /* hist is written only anyway */

    if (n <= 0)                          /* cannot happen (n >= 1) */
        return;

    /* --- few bins: break the dependency chains with partial histograms --- */
    if (nbins <= TILE_BINS) {
        long ntiles = TILE_MAX;

        while (ntiles > 1 && ntiles * nbins > 1024)
            ntiles >>= 1;

        /* the tiling pays for its setup only when n is reasonably large */
        if (ntiles >= 2 && n >= 16L * ntiles * nbins) {
            count_tiled(n, data, nbins, ntiles, hist);
            return;
        }
    }

    /* --- many bins but long runs of identical values --- */
    if (nbins > TILE_BINS && n >= 1024) {
        long m  = (n - 1) < 256L ? n - 1 : 256L;
        long eq = 0;
        long i;

        for (i = 0; i < m; ++i)
            eq += (data[i] == data[i + 1]);

        if (eq * 4 >= m * 3) {           /* >= 75% adjacent pairs equal */
            count_runs(n, data, hist);
            return;
        }
    }

    /* --- generic case --- */
    count_plain(n, data, hist);
}
