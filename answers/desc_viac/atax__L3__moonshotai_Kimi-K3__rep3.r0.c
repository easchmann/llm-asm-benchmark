/* atax: computes y = A^T * (A * x)
 *
 * A is m x n, row-major: A[i*n + j].
 * x and y have n elements, tmp has m elements (used for the intermediate).
 */
void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    long i, j;

    /* tmp = A * x  (m elements) */
    for (i = 0; i < m; i++) {
        const double *Ai = A + i * n;
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += Ai[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* y = A^T * tmp  (n elements) */
    for (j = 0; j < n; j++) {
        y[j] = 0.0;
    }
    for (i = 0; i < m; i++) {
        const double *Ai = A + i * n;
        double t = tmp[i];
        for (j = 0; j < n; j++) {
            y[j] += Ai[j] * t;
        }
    }
}
