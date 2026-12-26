#include <math.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    for (long i = 0; i < nbins; i++) {
        hist[i] = 0;
    }
    for (long i = 0; i < n; i++) {
        long idx = data[i];
        hist[idx]++;
    }
}
