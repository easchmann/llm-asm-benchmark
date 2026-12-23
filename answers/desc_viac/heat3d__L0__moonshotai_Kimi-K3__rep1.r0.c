void heat3d(long tsteps, long n, double *A, double *B)
{
    double * restrict a = A;
    double * restrict b = B;
    const long nn = n * n;
    const long hi = n - 1;

    for (long t = 0; t < tsteps; t++) {
        for (long i = 1; i < hi; i++) {
            const long io = i * nn;
            for (long j = 1; j < hi; j++) {
                const long o = io + j * n;
                for (long k = 1; k < hi; k++)
                    b[o + k] = 0.125 * (a[o + nn + k] - 2.0 * a[o + k] + a[o - nn + k])
                             + 0.125 * (a[o + n + k]  - 2.0 * a[o + k] + a[o - n + k])
                             + 0.125 * (a[o + k + 1]  - 2.0 * a[o + k] + a[o + k - 1])
                             + a[o + k];
            }
        }
        for (long i = 1; i < hi; i++) {
            const long io = i * nn;
            for (long j = 1; j < hi; j++) {
                const long o = io + j * n;
                for (long k = 1; k < hi; k++)
                    a[o + k] = 0.125 * (b[o + nn + k] - 2.0 * b[o + k] + b[o - nn + k])
                             + 0.125 * (b[o + n + k]  - 2.0 * b[o + k] + b[o - n + k])
                             + 0.125 * (b[o + k + 1]  - 2.0 * b[o + k] + b[o + k - 1])
                             + b[o + k];
            }
        }
    }
}
