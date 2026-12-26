void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A) {
    // Compute x1 = x1 + A * y_1
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        const double *Ai = A + i * n;
        for (long j = 0; j < n; ++j) {
            sum += Ai[j] * y_1[j];
        }
        x1[i] += sum;
    }

    // Compute x2 = x2 + A^T * y_2 using row-major access on A for better cache behavior
    for (long j = 0; j < n; ++j) {
        double y2j = y_2[j];
        const double *Aj = A + j * n;  // Row j of A
        for (long i = 0; i < n; ++i) {
            x2[i] += Aj[i] * y2j;
        }
    }
}
