#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    const double c2 = 0.125;
    long x, y, z, t;
    long nn = n * n;

    for (t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (x = 1; x <= n - 2; x++) {
            for (y = 1; y <= n - 2; y++) {
                double *a_mm = A + ((x - 1) * n + (y - 1)) * n;
                double *a_m0 = A + ((x - 1) * n +  y     ) * n;
                double *a_mp = A + ((x - 1) * n + (y + 1)) * n;
                double *a_0m = A + ((x    ) * n + (y - 1)) * n;
                double *a_00 = A + ((x    ) * n +  y     ) * n;
                double *a_0p = A + ((x    ) * n + (y + 1)) * n;
                double *a_pm = A + ((x + 1) * n + (y - 1)) * n;
                double *a_p0 = A + ((x + 1) * n +  y     ) * n;
                double *a_pp = A + ((x + 1) * n + (y + 1)) * n;
                double *brow = B + (x * n + y) * n;

                for (z = 1; z <= n - 2; z++) {
                    double c = a_00[z];
                    brow[z] = c
                        + c2 * (a_p0[z] - 2.0 * c + a_m0[z])
                        + c2 * (a_0p[z] - 2.0 * c + a_0m[z])
                        + c2 * (a_00[z + 1] - 2.0 * c + a_00[z - 1]);
                }
            }
        }

        /* Update A from B */
        for (x = 1; x <= n - 2; x++) {
            for (y = 1; y <= n - 2; y++) {
                double *b_m0 = B + ((x - 1) * n +  y     ) * n;
                double *b_0m = B + ((x    ) * n + (y - 1)) * n;
                double *b_00 = B + ((x    ) * n +  y     ) * n;
                double *b_0p = B + ((x    ) * n + (y + 1)) * n;
                double *b_p0 = B + ((x + 1) * n +  y     ) * n;
                double *arow = A + (x * n + y) * n;

                for (z = 1; z <= n - 2; z++) {
                    double c = b_00[z];
                    arow[z] = c
                        + c2 * (b_p0[z] - 2.0 * c + b_m0[z])
                        + c2 * (b_0p[z] - 2.0 * c + b_0m[z])
                        + c2 * (b_00[z + 1] - 2.0 * c + b_00[z - 1]);
                }
            }
        }

        (void)nn;
    }
}
