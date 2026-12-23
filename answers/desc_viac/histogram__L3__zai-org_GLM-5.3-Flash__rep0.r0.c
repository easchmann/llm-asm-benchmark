#include <stddef.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* hist contents are undefined on entry, so zero it first */
    for (long b = 0; b < nbins; ++b) {
        hist[b] = 0;
    }

    for (long i = 0; i < n; ++i) {
        hist[data[i]]++;
    }
}
