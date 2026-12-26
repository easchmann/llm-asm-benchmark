void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; i += 2) {
        const long rows = (i + 1 < n) ? 2 : 1;
        double *cr0 = C + i * n;
        const double *ar0 = A + i * m;
        long j = 0;

        /* Compute full 2-by-4 blocks while keeping the accumulators local. */
        if (rows == 2) {
            double *cr1 = cr0 + n;
            const double *ar1 = ar0 + m;

            for (; j + 3 <= i; j += 4) {
                const double *br0 = A + j * m;
                const double *br1 = br0 + m;
                const double *br2 = br1 + m;
                const double *br3 = br2 + m;

                double c00 = cr0[j]     * beta;
                double c01 = cr0[j + 1] * beta;
                double c02 = cr0[j + 2] * beta;
                double c03 = cr0[j + 3] * beta;
                double c10 = cr1[j]     * beta;
                double c11 = cr1[j + 1] * beta;
                double c12 = cr1[j + 2] * beta;
                double c13 = cr1[j + 3] * beta;

                for (long k = 0; k < m; ++k) {
                    const double a0 = alpha * ar0[k];
                    const double a1 = alpha * ar1[k];

                    double b = br0[k];
                    c00 += a0 * b;
                    c10 += a1 * b;

                    b = br1[k];
                    c01 += a0 * b;
                    c11 += a1 * b;

                    b = br2[k];
                    c02 += a0 * b;
                    c12 += a1 * b;

                    b = br3[k];
                    c03 += a0 * b;
                    c13 += a1 * b;
                }

                cr0[j]     = c00;
                cr0[j + 1] = c01;
                cr0[j + 2] = c02;
                cr0[j + 3] = c03;
                cr1[j]     = c10;
                cr1[j + 1] = c11;
                cr1[j + 2] = c12;
                cr1[j + 3] = c13;
            }
        }

        /* Remaining lower-triangular elements, including diagonal blocks. */
        for (; j < i + rows; ++j) {
            for (long r = 0; r < rows; ++r) {
                if (j <= i + r) {
                    const double *ar = A + (i + r) * m;
                    const double *br = A + j * m;
                    double *cp = C + (i + r) * n + j;
                    double value = *cp * beta;

                    for (long k = 0; k < m; ++k)
                        value += alpha * ar[k] * br[k];

                    *cp = value;
                }
            }
        }
    }
}
