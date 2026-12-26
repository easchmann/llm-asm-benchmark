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
                const double *Am1j = Am1 + j * n;      /* A[i-1][j][*] */
                const double *A0mj = A_0 + (j - 1) * n; /* A[i][j-1][*] */
                const double *A_0j = A_0 + j * n;       /* A[i][j][*]   */
                const double *A0pj = A_0 + (j + 1) * n; /* A[i][j+1][*] */
                const double *Ap1j = Ap1 + j * n;      /* A[i+1][j][*] */
                double *Boutj = Bout + j * n;
                for (k = 1; k <= n - 2; ++k) {
                    double aijk = A_0j[k];
                    Boutj[k] = aijk
                        + c * (Ap1j[k] - 2.0 * aijk + Am1j[k])
                        + c * (A0pj[k] - 2.0 * aijk + A0mj[k])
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
                const double *Bm1j = Bm1 + j * n;      /* B[i-1][j][*] */
                const double *B0mj = B_0 + (j - 1) * n; /* B[i][j-1][*] */
                const double *B_0j = B_0 + j * n;       /* B[i][j][*]   */
                const double *B0pj = B_0 + (j + 1) * n; /* B[i][j+1][*] */
                const double *Bp1j = Bp1 + j * n;      /* B[i+1][j][*] */
                double *Aoutj = Aout + j * n;
                for (k = 1; k <= n - 2; ++k) {
                    double bijk = B_0j[k];
                    Aoutj[k] = bijk
                        + c * (Bp1j[k] - 2.0 * bijk + Bm1j[k])
                        + c * (B0pj[k] - 2.0 * bijk + B0mj[k])
                        + c * (B_0j[k + 1] - 2.0 * bijk + B_0j[k - 1]);
                }
            }
        }
    }
}
