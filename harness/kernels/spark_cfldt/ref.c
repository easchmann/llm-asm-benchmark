#include <float.h>
#include <math.h>
enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };

double ref_spark_cfldt(long n, const double *q, double dx, double cfl)
{
    double inv = 1.0 / dx, maxrate = 0.0;
    for (long i = 0; i < n; i++) {
        const double *c = q + 7 * i;
        double u = c[VELX] < 0 ? -c[VELX] : c[VELX];
        double rate = (u + sqrt(c[GAMC] * c[PRES] / c[DENS])) * inv;
        if (rate * cfl > maxrate * cfl)
            maxrate = rate;
    }
    return maxrate != 0.0 ? cfl / maxrate : DBL_MAX;
}
