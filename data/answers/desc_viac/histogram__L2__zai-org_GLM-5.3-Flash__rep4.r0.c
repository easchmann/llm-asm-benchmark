/* call-id: 562261 */
#include <stddef.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* hist is output-only and initially undefined, so zero it first.
       Every data value is guaranteed to be in [0, nbins-1], and
       n >= 1, nbins >= 1, data and hist do not overlap. */
    for (long b = 0; b < nbins; ++b) {
        hist[b] = 0;
    }

    for (long i = 0; i < n; ++i) {
        long b = data[i];
        /* Input guarantee: 0 <= b < nbins, so no bounds check needed,
           but guard defensively anyway to keep memory safe. */
        if (b >= 0 && b < nbins) {
            ++hist[b];
        }
    }
}
