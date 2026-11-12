#include "bench.h"
#include <math.h>

void fft(long n, const double *tw, const double *x, double *y);
void ref_fft(long n, const double *tw, const double *x, double *y);

static long n;
static double *tw, *x, *y;

static void setup(int large)
{
    n = large ? 1L << 20 : 4096;
    tw = darr("tw", n, IN);
    for (long k = 0; k < n / 2; k++) {
        tw[2 * k] = cos(2 * 3.14159265358979323846 * k / n);
        tw[2 * k + 1] = -sin(2 * 3.14159265358979323846 * k / n);
    }
    x = darr("x", 2 * n, IN);
    y = darr("y", 2 * n, OUT);
}

static void call(int ref)
{
    if (ref)
        ref_fft(n, tw, x, y);
    else
        CALL(fft, n, tw, x, y);
}
