#include <stddef.h>

void histogram(long n, const long *data, long nbins, long *hist) {
    for (long b = 0; b < nbins; ++b) {
        hist[b] = 0;
    }
    for (long i = 0; i < n; ++i) {
        long value = data[i];
        hist[value] += 1;
    }
}
