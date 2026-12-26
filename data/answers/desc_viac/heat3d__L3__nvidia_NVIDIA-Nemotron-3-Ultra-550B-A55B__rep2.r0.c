void heat3d(long tsteps, long n, double *A, double *B) {
    long n2 = n * n;
    for (long step = 0; step < tsteps; step++) {
        /* Update B from A */
        for (long i = 1; i < n - 1; i++) {
            long i_n2 = i * n2;
            for (long j = 1; j < n - 1; j++) {
                long base = i_n2 + j * n;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double a = A[idx];
                    double diff = 0.125 * (
                        A[idx - n2] - 2.0 * a + A[idx + n2] +
                        A[idx - n] - 2.0 * a + A[idx + n] +
                        A[idx - 1] - 2.0 * a + A[idx + 1]
                    );
                    B[idx] = a + diff;
                }
            }
        }

        /* Update A from B */
        for (long i = 1; i < n - 1; i++) {
            long i_n2 = i * n2;
            for (long j = 1; j < n - 1; j++) {
                long base = i_n2 + j * n;
                for (long k = 1; k < n - 1; k++) {
                    long idx = base + k;
                    double b = B[idx];
                    double diff = 0.125 * (
                        B[idx - n2] - 2.0 * b + B[idx + n2] +
                        B[idx - n] - 2.0 * b + B[idx + n] +
                        B[idx - 1] - 2.0 * b + B[idx + 1]
                    );
                    A[idx] = b + diff;
                }
            }
        }
    }
}
