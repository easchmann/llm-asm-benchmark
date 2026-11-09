/* Spark flattening coefficient on a 1D x pencil.
 * q: 7 primitives per cell (DENS VELX VELY VELZ PRES GAMC RHOE), variable fastest,
 *    cells -3..n+2 (q points at cell -3).
 * flat[i], i = 0..n-1: minimum over ii = i-1..i+1 of the shock-steepness limiter. */
#define G 3
#define Q(i, v) q[7 * ((i) + G) + (v)]
enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };

void spark_flattening(long n, const double *q, double *flat)
{
    for (long i = 0; i < n; i++) {
        double m = 1.0;
        for (long ii = i - 1; ii <= i + 1; ii++) {
            double dp = Q(ii + 1, PRES) - Q(ii - 1, PRES);
            double dp2 = Q(ii + 2, PRES) - Q(ii - 2, PRES);
            double ad = dp < 0 ? -dp : dp, ad2 = dp2 < 0 ? -dp2 : dp2;
            double beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99);
            double z = ad / (Q(ii, GAMC) * Q(ii, PRES));
            double f = (0.85 - beta) / (0.85 - 0.75);
            f = f < 1.0 ? f : 1.0;
            f = f > 0.0 ? f : 0.0;
            if (Q(ii + 1, VELX) < Q(ii - 1, VELX)) {
                double fz = (0.75 - z) / (0.75 - 0.25);
                fz = fz < 1.0 ? fz : 1.0;
                f = f > fz ? f : fz;
            } else {
                f = 1.0;
            }
            m = m < f ? m : f;
        }
        flat[i] = m;
    }
}
