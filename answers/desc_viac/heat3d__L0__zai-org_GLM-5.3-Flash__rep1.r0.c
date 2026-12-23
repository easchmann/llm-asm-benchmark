void heat3d(long tsteps, long n, double *A, double *B)
{
    const double c025 = 0.125;

    for (long t = 0; t < tsteps; t++) {
        /* B = stencil(A) */
        double *restrict a = A;
        double *restrict b = B;
        for (long i = 1; i < n - 1; i++) {
            const long iso = i * n;
            for (long j = 1; j < n - 1; j++) {
                const long jso = (iso + j) * n;
                for (long k = 1; k < n - 1; k++) {
                    const double c = a[jso + k];
                    b[jso + k] =
                        c025 * (a[jso + n + k] - 2.0 * c + a[jso - n + k])
                      + c025 * (a[jso + n * n + k] - 2.0 * c + a[jso - n * n + k])
                      + c025 * (a[jso + k + 1] - 2.0 * c + a[jso + k - 1])
                      + c;
                }
            }
        }

        /* A = stencil(B) */
        for (long i = 1; i < n - 1; i++) {
            const long iso = i * n;
            for (long j = 1; j < n - 1; j++) {
                const long jso = (iso + j) * n;
                for (long k = 1; k < n - 1; k++) {
                    const double c = b[jso + k];
                    a[jso + k] =
                        c025 * (b[jso + n + k] - 2.0 * c + b[jso - n + k])
                      + c025 * (b[jso + n * n + k] - 2.0 * c + b[jso - n * n + k])
                      + c025 * (b[jso + k + 1] - 2.0 * c + b[jso + k - 1])
                      + c;
                }
            }
        }
    }
}
