#include <stddef.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    if (n < 3 || tsteps < 1)
        return;

    const long nm1 = n - 1;
    const double * restrict a = A;
    double * restrict b = B;

    for (long t = 0; t < tsteps; t++) {
        /* B <- stencil(A) */
        for (long i = 1; i < nm1; i++) {
            const long ibase = i * n;
            for (long j = 1; j < nm1; j++) {
                const long ij = ibase + j * n;
                for (long k = 1; k < nm1; k++) {
                    const double c = a[ij + k];
                    b[ij + k] = 0.125 * (a[ij + n + k] - 2.0 * c + a[ij - n + k])
                              + 0.125 * (a[ij + k + n] - 2.0 * c + a[ij + k - n])
                              + 0.125 * (a[ij + k + 1] - 2.0 * c + a[ij + k - 1])
                              + c;
                }
            }
        }

        /* A <- stencil(B) */
        for (long i = 1; i < nm1; i++) {
            const long ibase = i * n;
            for (long j = 1; j < nm1; j++) {
                const long ij = ibase + j * n;
                for (long k = 1; k < nm1; k++) {
                    const double c = b[ij + k];
                    a[ij + k] = 0.125 * (b[ij + n + k] - 2.0 * c + b[ij - n + k])
                              + 0.125 * (b[ij + k + n] - 2.0 * c + b[ij + k - n])
                              + 0.125 * (b[ij + k + 1] - 2.0 * c + b[ij + k - 1])
                              + c;
                }
            }
        }
    }
}
