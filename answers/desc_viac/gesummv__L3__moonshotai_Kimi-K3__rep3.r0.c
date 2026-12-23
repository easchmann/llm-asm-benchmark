/* gesummv: y = alpha * A * x + beta * B * x
 *
 * A and B are n x n row-major matrices; tmp, x, y are length-n vectors.
 * tmp is used as scratch for A*x.
 */
void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *Arow = A + i * n;
        const double *Brow = B + i * n;
        double sumA = 0.0;
        double sumB = 0.0;

        for (long j = 0; j < n; j++) {
            sumA += Arow[j] * x[j];
            sumB += Brow[j] * x[j];
        }

        tmp[i] = sumA;
        y[i] = alpha * sumA + beta * sumB;
    }
}
