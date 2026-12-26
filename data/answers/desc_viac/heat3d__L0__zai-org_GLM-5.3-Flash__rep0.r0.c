#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
#define AT(X, i, j, k) X[((i) * n + (j)) * n + (k)]

    const long n1 = n - 1;

    for (long t = 0; t < tsteps; t++) {

        /* A -> B */
        for (long i = 1; i < n1; i++) {
            for (long j = 1; j < n1; j++) {
                const long ij = (i * n + j) * n;
                long base = ij + 1;
                for (long k = 1; k < n1; k++, base++) {
                    const double *Ap = A + base;
                    const double c = Ap[0];
                    B[base] = 0.125 * (Ap[n] - 2.0 * c + Ap[-n])
                            + 0.125 * (Ap[n * n] - 2.0 * c + Ap[-n * n])
                            + 0.125 * (Ap[1] - 2.0 * c + Ap[-1])
                            + c;
                }
            }
        }

        /* B -> A */
        for (long i = 1; i < n1; i++) {
            for (long j = 1; j < n1; j++) {
                const long ij = (i * n + j) * n;
                long base = ij + 1;
                for (long k = 1; k < n1; k++, base++) {
                    const double *Bp = B + base;
                    const double c = Bp[0];
                    A[base] = 0.125 * (Bp[n] - 2.0 * c + Bp[-n])
                            + 0.125 * (Bp[n * n] - 2.0 * c + Bp[-n * n])
                            + 0.125 * (Bp[1] - 2.0 * c + Bp[-1])
                            + c;
                }
            }
        }
    }

#undef AT
}
