/*
 * mm2.c
 *
 *   void mm2(long ni, long nj, long nk, long nl,
 *            double alpha, double beta,
 *            double *tmp, const double *A, const double *B,
 *            const double *C, double *D)
 *
 * Computes      D = beta * D + alpha * (A * B * C)
 *
 *   A   : ni x nk        B : nk x nj        C  : nj x nl
 *   D   : ni x nl        (read and written)
 *   tmp : ni x nj        (scratch: holds alpha * A * B)
 *
 * All matrices are stored row-major: element (i,j) of a matrix with c columns
 * lives at index i*c + j.  The buffers do not overlap and all sizes are >= 1.
 *
 * Implementation:
 *   pass 1:  T = alpha*A*B
 *     The tile [i0:i1) x [j0:j1) of T is zeroed and then updated with
 *     T[i,:] += (alpha*A[i,k]) * B[k,:]  over all k.  Both T's row and B's row
 *     are contiguous, so the inner loop streams through memory and vectorizes;
 *     blocking on i keeps a small tile of T in L1 while a row of B is reused
 *     across several rows of A.
 *   pass 2:  D = beta*D + T*C
 *     D rows are first scaled by beta, then for each row of C a saxpy updates a
 *     small block of rows/cols of D.  Blocking on l keeps the touched D tile and
 *     the C row in L1.
 *
 *   The (k) and (j) accumulations run in ascending order and alpha is folded
 *   into the first product, matching a straightforward reference computation
 *   up to floating-point rounding.
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B, const double *C,
         double *D)
{
    double       *restrict T  = tmp;
    const double *restrict Ap = A;
    const double *restrict Bp = B;
    const double *restrict Cp = C;
    double       *restrict Dp = D;

    /* cache blocking parameters (in elements) */
    enum { IB = 8, JB = 128, LB = 128 };

    long i, j, k, l;

    if (ni <= 0 || nj <= 0 || nk <= 0 || nl <= 0) return;

    /* ------------------------------------------------------------------
     * pass 1:  T = alpha * A * B        A: ni x nk,  B: nk x nj
     * ------------------------------------------------------------------ */
    for (long i0 = 0; i0 < ni; i0 += IB) {
        const long i1 = (ni - i0 < IB) ? ni : i0 + IB;

        for (long j0 = 0; j0 < nj; j0 += JB) {
            const long j1 = (nj - j0 < JB) ? nj : j0 + JB;
            const long jm = j1 - j0;

            /* zero the current tile of T */
            for (i = i0; i < i1; ++i) {
                double *restrict tp = T + i * nj + j0;
                for (j = 0; j < jm; ++j) {
                    tp[j] = 0.0;
                }
            }

            /* accumulate T[i,:] += alpha*A[i,k] * B[k,:] for every k */
            for (k = 0; k < nk; ++k) {
                const double *restrict bp = Bp + k * nj + j0;

                for (i = i0; i < i1; ++i) {
                    const double av = alpha * Ap[i * nk + k];
                    double *restrict tp = T + i * nj + j0;

                    for (j = 0; j < jm; ++j) {
                        tp[j] = tp[j] + av * bp[j];
                    }
                }
            }
        }
    }

    /* ------------------------------------------------------------------
     * pass 2:  D = beta * D + T * C     T: ni x nj,  C: nj x nl
     * ------------------------------------------------------------------ */
    for (long i0 = 0; i0 < ni; i0 += IB) {
        const long i1 = (ni - i0 < IB) ? ni : i0 + IB;

        /* scale the initial values of D by beta */
        for (i = i0; i < i1; ++i) {
            double *restrict dp = Dp + i * nl;
            for (l = 0; l < nl; ++l) {
                dp[l] = beta * dp[l];
            }
        }

        for (j = 0; j < nj; ++j) {
            const double *restrict cp = Cp + j * nl;

            for (long l0 = 0; l0 < nl; l0 += LB) {
                const long l1 = (nl - l0 < LB) ? nl : l0 + LB;
                const long lm = l1 - l0;

                for (i = i0; i < i1; ++i) {
                    const double t = T[i * nj + j];
                    double *restrict dp = Dp + i * nl + l0;
                    const double *restrict cpp = cp + l0;

                    for (l = 0; l < lm; ++l) {
                        dp[l] = dp[l] + t * cpp[l];
                    }
                }
            }
        }
    }
}
