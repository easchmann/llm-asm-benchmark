void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A) {
    /* x1 = x1 + A * y_1 */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        const double *A_row = A + i * n;
        for (long j = 0; j < n; j++) {
            sum += A_row[j] * y_1[j];
        }
        x1[i] += sum;
    }

    /* x2 = x2 + A^T * y_2 */
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        for (long j = 0; j < n; j++) {
            sum += A[j * n + i] * y_2[j];
        }
        x2[i] += sum;
    }
}
