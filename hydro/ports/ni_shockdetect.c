/* NewImpl shock detector on a 1D x pencil.
 * q: 7 primitives per cell, variable fastest, cells -1..n (q points at cell -1).
 * shock[i] = 1 if cell i (0..n-1) is in a shock, else 0. */
#include <float.h>
#include <math.h>
#define G 1
#define Q(i, v) q[7 * ((i) + G) + (v)]
enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };

static double sound(const double *q, long i, double guard)
{
    double r = Q(i, DENS);
    r = r > guard ? r : guard;
    return sqrt(Q(i, GAMC) * Q(i, PRES) / r);
}

void ni_shockdetect(long n, const double *q, double tiny, long *shock)
{
    for (long i = 0; i < n; i++) {
        double minp = DBL_MAX, minc = DBL_MAX;
        for (long ii = i - 1; ii <= i + 1; ii++) {
            double p = Q(ii, PRES), c = sound(q, ii, tiny);
            minp = minp < p ? minp : p;
            minc = minc < c ? minc : c;
        }
        double divv = 0.5 * (Q(i + 1, VELX) - Q(i - 1, VELX));
        double gradp = 0.5 * (Q(i + 1, PRES) - Q(i - 1, PRES));
        gradp = gradp < 0 ? -gradp : gradp;
        shock[i] = gradp >= 0.5 * minp && divv <= -(0.1 * minc);
    }
}
