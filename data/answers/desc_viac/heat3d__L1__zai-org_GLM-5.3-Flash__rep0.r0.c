#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    const double c = 0.125;
    long i, j, k, t;

    for (t = 0; t < tsteps; ++t) {
        /* B[i][j][k] <- stencil of A */
        for (i = 1; i <= n - 2; ++i) {
            const double *Am1 = A + ((i - 1) * n) * n;
            const double *A_0 = A + (i * n) * n;
            const double *Ap1 = A + ((i + 1) * n) * n;
            double *Bout = B + (i * n) * n;
            for (j = 1; j <= n - 2; ++j) {
                const double *Am1j = Am1 + j * n;
                const double *A_0j = A_0 + j * n;
                const double *Ap1j = Ap1 + j * n;
                double *Boutj = Bout + j * n;
                const long j_m = j - 1;
                const long j_p = j + 1;
                for (k = 1; k <= n - 2; ++k) {
                    double aijk = A_0j[k];
                    Boutj[k] = aijk
                        + c * (Ap1j[k] - 2.0 * aijk + Am1j[k])
                        + c * (A_0j[j_p * n + k] - 2.0 * aijk + A_0j[j_m * n + k])
                        + c * (A_0j[k + 1] - 2.0 * aijk + A_0j[k - 1]);
                }
            }
        }

        /* A[i][j][k] <- stencil of B */
        for (i = 1; i <= n - 2; ++i) {
            const double *Bm1 = B + ((i - 1) * n) * n;
            const double *B_0 = B + (i * n) * n;
            const double *Bp1 = B + ((i + 1) * n) * n;
            double *Aout = A + (i * n) * n;
            for (j = 1; j <= n - 2; ++j) {
                const double *Bm1j = Bm1 + j * n;
                const double *B_0j = B_0 + j * n;
                const double *Bp1j = Bp1 + j * n;
                double *Aoutj = Aout + j * n;
                const long j_m = j - 1;
                const long j_p = j + 1;
                for (k = 1; k <= n - 2; ++k) {
                    double bijk = B_0j[k];
                    Aoutj[k] = bijk
                        + c * (Bp1j[k] - 2.0 * bijk + Bm1j[k])
                        + c * (B_0j[j_p * n + k] - 2.0 * bijk + B_0j[j_m * n + k])
                        + c * (B_0j[k + 1] - 2.0 * bijk + B_0j[k - 1]);
                }
            }
        }
    }
}
