#include <math.h>

void heat3d(long tsteps, long n, double *A, double *B)
{
    const double c = 0.125;
    const long n2 = n * n;

    for (long t = 0; t < tsteps; ++t) {
        /* Step 1: B = A + 0.125 * (D_i A + D_j A + D_k A) on interior */
        for (long i = 1; i <= n - 2; ++i) {
            const long ai = i * n2;
            const long am = (i - 1) * n2;
            const long ap = (i + 1) * n2;
            for (long j = 1; j <= n - 2; ++j) {
                const long aij = ai + j * n;
                const long ajm = ai + (j - 1) * n;
                const long ajp = ai + (j + 1) * n;
                const long amj = am + j * n;
                const long apj = ap + j * n;
                for (long k = 1; k <= n - 2; ++k) {
                    const long idx = aij + k;
                    const double a0 = A[idx];
                    const double di = A[apj + k] - 2.0 * a0 + A[amj + k];
                    const double dj = A[ajp + k] - 2.0 * a0 + A[ajm + k];
                    const double dk = A[idx + 1] - 2.0 * a0 + A[idx - 1];
                    B[idx] = a0 + c * (di + dj + dk);
                }
            }
        }

        /* Step 2: A = B + 0.125 * (D_i B + D_j B + D_k B) on interior */
        for (long i = 1; i <= n - 2; ++i) {
            const long bi = i * n2;
            const long bm = (i - 1) * n2;
            const long bp = (i + 1) * n2;
            for (long j = 1; j <= n - 2; ++j) {
                const long bij = bi + j * n;
                const long bjm = bi + (j - 1) * n;
                const long bjp = bi + (j + 1) * n;
                const long bmj = bm + j * n;
                const long bpj = bp + j * n;
                for (long k = 1; k <= n - 2; ++k) {
                    const long idx = bij + k;
                    const double b0 = B[idx];
                    const double di = B[bpj + k] - 2.0 * b0 + B[bmj + k];
                    const double dj = B[bjp + k] - 2.0 * b0 + B[bjm + k];
                    const double dk = B[idx + 1] - 2.0 * b0 + B[idx - 1];
                    A[idx] = b0 + c * (di + dj + dk);
                }
            }
        }
    }
}
