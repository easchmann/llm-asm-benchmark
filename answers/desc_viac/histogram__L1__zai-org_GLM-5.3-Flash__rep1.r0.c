#include <stddef.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    for (long j = 0; j < nbins; ++j) {
        hist[j] = 0;
    }
    for (long i = 0; i < n; ++i) {
        hist[data[i]] += 1;
    }
}
