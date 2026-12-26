void jacobi1d(long tsteps, long n, double *A, double *B) {
    for (long step = 0; step < tsteps; ++step) {
        // Update interior of B using values from A
        for (long i = 1; i < n - 1; ++i) {
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
        }
        // Update interior of A using values from B
        for (long i = 1; i < n - 1; ++i) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
        }
    }
}
