/*
 * gesummv
 *
 *   tmp_i = (A * x)_i
 *   y_i   = alpha * (A * x)_i + beta * (B * x)_i
 *
 * A and B are n x n matrices in row-major order: element (i, j) is at
 * index i * n + j.  tmp, x and y are vectors of length n.  tmp is used
 * only as scratch space for the intermediate result A * x.
 */

void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    long i, j;

    for (i = 0; i < n; ++i) {
        const double *a_row = A + i * n;
        const double *b_row = B + i * n;

        double acc_a = 0.0;
        double acc_b = 0.0;

        for (j = 0; j < n; ++j) {
            double xj = x[j];
            acc_a += a_row[j] * xj;
            acc_b += b_row[j] * xj;
        }

        tmp[i] = acc_a;
        y[i] = alpha * acc_a + beta * acc_b;
    }
}
