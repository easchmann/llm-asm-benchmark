/*
 * gesummv:  y = alpha * (A * x) + beta * (B * x)
 *
 * A, B : n x n matrices in row-major order (element (i,j) at index i*n + j)
 * tmp  : scratch vector of n doubles (final contents are not checked)
 * x    : input vector of n doubles
 * y    : output vector of n doubles
 *
 * The kernel is memory bound for large n and latency bound for small n.
 * Two rows are accumulated simultaneously, which
 *   - creates four independent reduction chains (so the FMA latency is hidden
 *     and gcc can issue two FMAs per cycle even without vectorisation), and
 *   - reduces the loop overhead and the number of x loads per output element.
 * The inner loop has 2*x+2*x+1 loads per iteration and 4 FMAs per iteration,
 * which is exactly the shape a good auto-vectoriser wants (several
 * independent reductions over the same index).
 * With -ffast-math/-fassociative-math gcc turns the inner loop into four
 * packed FMA reductions over x.
 * Also, per row only one store to tmp is issued instead of one per j.
 */

void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y);

void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    /* The caller guarantees that the five arrays do not overlap, so we may
       describe them as non-aliasing to the optimiser. */
    const double * restrict arow = A;
    const double * restrict brow = B;
    const double * restrict xvec = x;
    double * restrict tvec = tmp;
    double * restrict yvec = y;

    long i = 0;

    /* --- main part: two rows per iteration ------------------------------ */
    for (; i + 1 < n; i += 2) {
        const double * restrict a0 = arow;
        const double * restrict a1 = arow + n;
        const double * restrict b0 = brow;
        const double * restrict b1 = brow + n;

        double sa0 = 0.0, sa1 = 0.0;
        double sb0 = 0.0, sb1 = 0.0;

        for (long j = 0; j < n; ++j) {
            double xj = xvec[j];
            sa0 = a0[j] * xj + sa0;
            sa1 = a1[j] * xj + sa1;
            sb0 = b0[j] * xj + sb0;
            sb1 = b1[j] * xj + sb1;
        }

        tvec[i]     = sa0;
        tvec[i + 1] = sa1;
        yvec[i]     = alpha * sa0 + beta * sb0;
        yvec[i + 1] = alpha * sa1 + beta * sb1;

        arow += 2 * n;
        brow += 2 * n;
    }

    /* --- optional single remaining row (n odd) -------------------------- */
    if (i < n) {
        double sa0 = 0.0, sb0 = 0.0;

        for (long j = 0; j < n; ++j) {
            double xj = xvec[j];
            sa0 = arow[j] * xj + sa0;
            sb0 = brow[j] * xj + sb0;
        }

        tvec[i] = sa0;
        yvec[i] = alpha * sa0 + beta * sb0;
    }
}
