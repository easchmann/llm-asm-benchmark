/* hist[b] = |{ i : data[i] == b }| for 0 <= b < nbins.
 *
 * data has n elements, all in [0, nbins-1]; hist has nbins elements and is
 * written only (its previous contents are meaningless).  data and hist do not
 * overlap.
 */

/* Multiple independent accumulator tiles.  When few bins are used, updates to
 * the same memory location end up close to each other and the machine has to
 * wait for store-to-load forwarding; spreading the counters over several tiles
 * removes those false dependency chains.  The tiles are still small enough to
 * live in L1 data cache. */
#define H_TILES_SLOTS   1024 /* number of 64-bit counters ( = 8 KiB ) */
#define H_TILES_MAXST   16   /* at most this many tiles                */
#define H_TILES_MAXBINS 512  /* tile size never goes below 2 tiles     */
#define H_TILES_MINN    4096 /* enough work to pay for the merging pass*/

void histogram(long n, const long *data, long nbins, long *hist)
{
    long b;
    long i;

    /* The output must hold counts in every element. */
    for (b = 0; b < nbins; ++b)
        hist[b] = 0;

    if (nbins <= 0 || n <= 0)
        return;

    if (nbins <= H_TILES_MAXBINS && n >= H_TILES_MINN) {
        long tiles[H_TILES_SLOTS];
        long streams = H_TILES_SLOTS / nbins;
        long used;
        long s;

        if (streams > H_TILES_MAXST)
            streams = H_TILES_MAXST;

        used = streams * nbins;
        for (i = 0; i < used; ++i)
            tiles[i] = 0;

        /* Count into the tiles, rotating over them one element at a time. */
        {
            const long *p = data;
            const long *pend = data + n;
            long *cur = tiles;
            const long *wrap = tiles + used;

            do {
                cur[*p] += 1;
                cur += nbins;
                if (cur == wrap)
                    cur = tiles;
                ++p;
            } while (p != pend);
        }

        /* Merge the tiles into the caller's histogram. */
        for (s = 0; s < streams; ++s) {
            const long *q = tiles + s * nbins;
            for (b = 0; b < nbins; ++b)
                hist[b] += q[b];
        }
        return;
    }

    /* General case: one straight pass over the input.  The indices are known
       to lie inside [0, nbins), so no bounds test is needed. */
    {
        const long *p = data;
        const long *pend = data + n;
        long *h = hist;

        do {
            h[*p] += 1;
            ++p;
        } while (p != pend);
    }
}
