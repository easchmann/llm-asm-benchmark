void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A) {
    /* Compute x1 += A * y_1 */
    for (long i = 0; i < n; ++i) {
        for (long j = 0; j < n; ++j) {
            x1[i] += A[i * n + j] * y_1[j];
        }
    }

    /* Compute x2 += A^T * y_2 */
    /* Loop order swapped for sequential access to A in the inner loop */
    for (long j = 0; j < n; ++j) {
        double y2j = y_2[j];
        for (long i = 0; i < n; ++i) {
            x2[i] += A[j * n + i] * y2j;
        }
    }
}
