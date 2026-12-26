/* histogram.c
 *
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * Computes bin counts: after the call
 *     hist[b] == number of indices i in [0, n) with data[i] == b
 * for every b in [0, nbins).
 *
 * Preconditions guaranteed by the caller:
 *   - n >= 1, nbins >= 1
 *   - data holds n elements, each with 0 <= data[i] <= nbins-1
 *   - hist holds nbins elements; it is output only and is fully overwritten
 *   - data and hist do not overlap
 */

void histogram(long n, const long *data, long nbins, long *hist)
{
    long i;

    /* Zero the output.  gcc recognises this trip-counted store loop and
     * emits vectorised stores (rep stosq / SSE stores) instead of a scalar
     * loop at -O3, so no memset wrapper is needed. */
    for (i = 0; i < nbins; ++i) {
        hist[i] = 0;
    }

    /* Accumulate the counts.
     *
     * Loads from data are sequential, so they prefetch well; the updates
     * into hist are a branch-free load/add/store at an unpredictable
     * address.  Walking with pointers lets the trip count be computed once
     * and keeps the loop body minimal; gcc unrolls it at -O3, which
     * interleaves independent updates and hides the memory-ordering stalls
     * that a single hard-carried dependency chain would suffer. */
    {
        const long *p = data;
        const long *const end = data + n;

        while (p != end) {
            ++hist[*p];
            ++p;
        }
    }
}
