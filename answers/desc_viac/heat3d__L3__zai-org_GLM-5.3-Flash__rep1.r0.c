#include <math.h>

static void heat3d_step(const double *restrict in, double *restrict out,
                        long n)
{
    const double c = 0.125;

    for (long i = 1; i <= n - 2; ++i) {
        const long base_i = i * n * n;
        const long base_im = base_i - n * n;
        const long base_ip = base_i + n * n;

        for (long j = 1; j <= n - 2; ++j) {
            const long row_ij  = base_i + j * n;
            const long row_imj = base_im + j * n;
            const long row_ipj = base_ip + j * n;
            const long row_ijm = row_ij - n;
            const long row_ijp = row_ij + n;

            for (long k = 1; k <= n - 2; ++k) {
                const double a = in[row_ij + k];
                out[row_ij + k] = a
                    + c * (in[row_ij + k - 1]  - 2.0 * a + in[row_ij + k + 1])
                    + c * (in[row_ijm + k]     - 2.0 * a + in[row_ijp + k])
                    + c * (in[row_imj + k]     - 2.0 * a + in[row_ipj + k]);
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    if (tsteps < 1 || n < 3)
        return;

    for (long t = 0; t < tsteps; ++t) {
        heat3d_step(A, B, n);
        heat3d_step(B, A, n);
    }
}
