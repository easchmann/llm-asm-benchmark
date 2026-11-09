/* NewImpl flattening coefficient on a 1D x pencil (cell-local, one-sided compression test).
 * q: 7 primitives per cell (DENS VELX VELY VELZ PRES GAMC RHOE), variable fastest,
 *    cells -2..n+1 (q points at cell -2).
 * flat[i], i = 0..n-1. */
#define G 2
#define Q(i, v) q[7 * ((i) + G) + (v)]
enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };

void ni_flattening(long n, const double *q, double *flat)
{
    for (long i = 0; i < n; i++) {
        double dp = Q(i + 1, PRES) - Q(i - 1, PRES);
        double dp2 = Q(i + 2, PRES) - Q(i - 2, PRES);
        dp = dp < 0 ? -dp : dp;
        dp2 = dp2 < 0 ? -dp2 : dp2;
        double b = dp / (dp2 > 1e-99 ? dp2 : 1e-99);
        double z = dp / (Q(i, GAMC) * Q(i, PRES));
        double a = (0.85 - b) / 0.10;
        a = a < 1.0 ? a : 1.0;
        a = a > 0.0 ? a : 0.0;
        double f = 1.0;
        if (Q(i + 1, VELX) < Q(i, VELX)) {
            double fz = (0.75 - z) / 0.50;
            fz = fz < 1.0 ? fz : 1.0;
            f = a > fz ? a : fz;
        }
        flat[i] = f < 1.0 ? f : 1.0;
    }
}
