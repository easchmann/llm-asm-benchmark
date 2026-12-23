void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* x1 += A * y_1 */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[i * n + j] * y_1[j];
        }
        x1[i] += sum;
    }

    /* x2 += A^T * y_2, i.e., x2[i] += sum_j A[j][i] * y_2[j] */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[j * n + i] * y_2[j];
        }
        x2[i] += sum;
    }
}
