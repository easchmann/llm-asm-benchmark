/*
 * gesummv —  y = alpha * (A * x) + beta * (B * x)
 *
 *   A, B : n x n matrices, row-major, element (i, j) at index i * n + j
 *   tmp  : length-n scratch vector (its final contents are irrelevant)
 *   x, y : length-n vectors; y is output only
 *
 * The two dot products are accumulated in exactly the same order as the
 * reference loop ("val * x[j] + acc"), so the floating-point result is
 * bit-identical to the naive implementation.  All intermediate values live
 * in local scalar accumulators, which means the inner loop performs no
 * loads or stores and keeps its state in registers (and lets the compiler
 * vectorise it wherever reassociation is allowed, e.g. with -ffast-math).
 */

void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    /* The contract states that no two arrays overlap.  Local views let the
     * compiler exploit that while keeping the required public signature
     * untouched. */
    const double *restrict a = A;
    const double *restrict b = B;
    const double *restrict xs = x;
    double *restrict ts = tmp;
    double *restrict ys = y;

    for (long i = 0; i < n; ++i) {
        const long base = i * n;
        double acc_a = 0.0;
        double acc_b = 0.0;

        for (long j = 0; j < n; ++j) {
            const double xj = xs[j];
            acc_a = a[base + j] * xj + acc_a;
            acc_b = b[base + j] * xj + acc_b;
        }

        ts[i] = acc_a;
        ys[i] = alpha * acc_a + beta * acc_b;
    }
}
