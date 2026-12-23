void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* Compute x1 += A * y_1 (A is row-major) */
    for (i = 0; i < n; ++i) {
        double sum = 0.0;
        const double *A_row = A + i * n;
        for (j = 0; j < n; ++j) {
            sum += A_row[j] * y_1[j];
        }
        x1[i] += sum;
    }

    /* Compute x2 += A^T * y_2 */
    for (i = 0; i < n; ++i) {
        double sum = 0.0;
        for (j = 0; j < n; ++j) {
            /* A[j][i] is the (j,i) element of A, i.e., A^T[i][j] */
            sum += A[j * n + i] * y_2[j];
        }
        x2[i] += sum;
    }
}
