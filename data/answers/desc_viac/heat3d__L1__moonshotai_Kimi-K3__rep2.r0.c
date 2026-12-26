void heat3d(long tsteps, long n, double *A, double *B);

static void step(long n, const double *restrict src, double *restrict dst)
{
    const long nn = n * n;

    for (long i = 1; i < n - 1; i++) {
        for (long j = 1; j < n - 1; j++) {
            const long base = (i * n + j) * n;
            for (long k = 1; k < n - 1; k++) {
                const long idx = base + k;
                dst[idx] = src[idx]
                    + 0.125 * (src[idx + nn] - 2.0 * src[idx] + src[idx - nn])
                    + 0.125 * (src[idx + n]  - 2.0 * src[idx] + src[idx - n])
                    + 0.125 * (src[idx + 1]  - 2.0 * src[idx] + src[idx - 1]);
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        step(n, A, B);
        step(n, B, A);
    }
}
