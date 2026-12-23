#include <string.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    memset(hist, 0, (size_t)nbins * sizeof(long));
    for (long i = 0; i < n; i++) {
        hist[data[i]]++;
    }
}
