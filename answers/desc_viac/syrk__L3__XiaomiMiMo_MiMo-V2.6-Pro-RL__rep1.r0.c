/*
 * syrk: C := alpha * A * A^T + beta * C
 *
 * C is n x n, A is n x m, both row-major:
 *   element (i, j) of a matrix with c columns lives at index i*c + j.
 *
 * Only the lower triangle of C (j <= i) is updated; entries with j > i are
 * left exactly as they were.  C and A do not overlap, n >= 1, m >= 1.
 */

void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    /* Local restrict copies: C and A are guaranteed not to overlap. */
    double * restrict Cp = C;
    const double * restrict Ap = A;

    for (long i = 0; i < n; ++i) {
        const size_t cbase = (size_t)i * (size_t)n;   /* row i of C, n columns */
        const size_t abase = (size_t)i * (size_t)m;   /* row i of A, m columns */
        const double * restrict row_i = Ap + abase;

        /* j <= i: lower triangle including the diagonal */
        for (long j = 0; j <= i; ++j) {
            const double * restrict row_j = Ap + (size_t)j * (size_t)m;
            double s = 0.0;
            long k;

            /* s = dot(row_i, row_j) = (A * A^T)[i][j] */
            for (k = 0; k < m; ++k) {
                s += row_i[k] * row_j[k];
            }

            {
                const size_t idx = cbase + (size_t)j;
                Cp[idx] = alpha * s + beta * Cp[idx];
            }
        }
    }
}
