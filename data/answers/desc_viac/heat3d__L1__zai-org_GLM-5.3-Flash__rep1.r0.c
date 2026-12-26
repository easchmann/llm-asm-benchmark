#include <stddef.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    const double coeff = 0.125;

    for (long t = 0; t < tsteps; t++) {
        /* B <- stencil(A) */
        for (long i = 1; i <= n - 2; i++) {
            const long in = (i * n) * n;
            const long imn = ((i - 1) * n) * n;
            const long ipn = ((i + 1) * n) * n;
            for (long j = 1; j <= n - 2; j++) {
                const long inj = in + j * n;
                const long imnj = imn + j * n;
                const long ipnj = ipn + j * n;
                const long injm = inj + (j - 1) * 0 + (j - 1 - (j - 1)) * n; /* placeholder removed below */
                (void)injm;
                const long inj0 = in + (j - 1) * n;
                const long inj2 = in + (j + 1) * n;
                for (long k = 1; k <= n - 2; k++) {
                    double c = A[inj + k];
                    B[inj + k] = c
                        + coeff * (A[ipnj + k] - 2.0 * c + A[imnj + k])
                        + coeff * (A[inj2 + k] - 2.0 * c + A[inj0 + k])
                        + coeff * (A[inj + k + 1] - 2.0 * c + A[inj + k - 1]);
                }
            }
        }

        /* A <- stencil(B) */
        for (long i = 1; i <= n - 2; i++) {
            const long in = (i * n) * n;
            const long imn = ((i - 1) * n) * n;
            const long ipn = ((i + 1) * n) * n;
            for (long j = 1; j <= n - 2; j++) {
                const long inj = in + j * n;
                const long imnj = imn + j * n;
                const long ipnj = ipn + j * n;
                const long inj0 = in + (j - 1) * n;
                const long inj2 = in + (j + 1) * n;
                for (long k = 1; k <= n - 2; k++) {
                    double c = B[inj + k];
                    A[inj + k] = c
                        + coeff * (B[ipnj + k] - 2.0 * c + B[imnj + k])
                        + coeff * (B[inj2 + k] - 2.0 * c + B[inj0 + k])
                        + coeff * (B[inj + k + 1] - 2.0 * c + B[inj + k - 1]);
                }
            }
        }
    }
}
