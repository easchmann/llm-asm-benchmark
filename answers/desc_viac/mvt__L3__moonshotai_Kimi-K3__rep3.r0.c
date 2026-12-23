/* call-id: 203035 */

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    /* x1 += A * y_1 */
    for (i = 0; i < n; i++) {
        double sum = x1[i];
        for (j = 0; j < n; j++) {
            sum += A[i * n + j] * y_1[j];
        }
        x1[i] = sum;
    }

    /* x2 += A^T * y_2 */
    for (i = 0; i < n; i++) {
        double sum = x2[i];
        for (j = 0; j < n; j++) {
            sum += A[j * n + i] * y_2[j];
        }
        x2[i] = sum;
    }
}
