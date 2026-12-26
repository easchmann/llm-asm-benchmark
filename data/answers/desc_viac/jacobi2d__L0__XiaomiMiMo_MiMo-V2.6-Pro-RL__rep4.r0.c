/*
 * jacobi2d  --  two alternating 5-point Jacobi sweeps on an n x n grid.
 *
 *   A, B : n x n double matrices, row-major (element (i,j) at i*n + j).
 *   Only the interior (1 <= i,j <= n-2) is written; the frame of both
 *   matrices is the fixed boundary condition and is left untouched.
 *   A and B never overlap.
 *
 *   B(i,j) = 0.2 * (A(i,j) + A(i,j-1) + A(i,j+1) + A(i+1,j) + A(i-1,j))
 *   A(i,j) = 0.2 * (B(i,j) + B(i,j-1) + B(i,j+1) + B(i+1,j) + B(i-1,j))
 *
 * Implementation notes:
 *   - Each sweep streams forward through memory: for output row i we read
 *     source rows i-1, i and i+1 (three read streams) and write row i of the
 *     destination (one write stream).  Access is therefore sequential and
 *     the hardware prefetchers do the work.
 *   - The `restrict` qualifiers on A and B (harmless for any compatible
 *     declaration of the function) tell the compiler that the read stream
 *     and the write stream are disjoint, which allows the inner loop to be
 *     vectorised without alias checks.  All five operands are added in the
 *     exact order of the reference code, so the arithmetic is not reordered.
 */

void jacobi2d(long tsteps, long n, double *restrict A, double *restrict B)
{
    if (n < 3) return;                 /* guard; nothing interior to write */

    for (long t = 0; t < tsteps; ++t) {

        /* ---- B <- 0.2 * stencil(A) ------------------------------------ */
        {
            const double *up  = A;              /* row i-1 */
            const double *mid = A + n;          /* row i   */
            const double *dn  = A + 2 * n;      /* row i+1 */
            double       *out = B + n;          /* row i   */

            for (long i = 1; i < n - 1; ++i) {
                for (long j = 1; j < n - 1; ++j) {
                    double s = mid[j];
                    s += mid[j - 1];
                    s += mid[j + 1];
                    s += dn[j];
                    s += up[j];
                    out[j] = 0.2 * s;
                }
                up  = mid;
                mid = dn;
                dn += n;
                out += n;
            }
        }

        /* ---- A <- 0.2 * stencil(B) ------------------------------------ */
        {
            const double *up  = B;
            const double *mid = B + n;
            const double *dn  = B + 2 * n;
            double       *out = A + n;

            for (long i = 1; i < n - 1; ++i) {
                for (long j = 1; j < n - 1; ++j) {
                    double s = mid[j];
                    s += mid[j - 1];
                    s += mid[j + 1];
                    s += dn[j];
                    s += up[j];
                    out[j] = 0.2 * s;
                }
                up  = mid;
                mid = dn;
                dn += n;
                out += n;
            }
        }
    }
}
