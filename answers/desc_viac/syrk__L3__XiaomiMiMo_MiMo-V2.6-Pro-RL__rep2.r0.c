/*  syrk :  C := alpha * A * A^T + beta * C      (lower triangle of C only)

    C : n x n, row major   -> C[i][j] is at C[i*n + j]
    A : n x m, row major   -> A[i][k] is at A[i*m + k]

    Only entries with j <= i are read or written; the strict upper triangle
    of C is left completely unchanged.
*/

void syrk(long n, long m, double alpha, double beta,
          double *C, const double *A)
{
    const unsigned long N = (unsigned long)n;
    const unsigned long M = (unsigned long)m;

    /* blocking parameters */
    const unsigned long NB = 32UL;   /* rows/columns of one C tile       */
    const unsigned long KC = 256UL;  /* columns of A handled per k sweep */

    unsigned long i, j, k;

    if (n <= 0 || m <= 0)
        return;

    /* ---- 1) C := beta * C   (lower triangle, including the diagonal) ---- */
    if (beta != 1.0) {
        for (i = 0; i < N; i++) {
            double *Ci = C + i * N;
            for (j = 0; j <= i; j++)
                Ci[j] = beta * Ci[j];
        }
    }

    /* ---- 2) C[i][j] += alpha * sum_k A[i][k]*A[j][k],  for j <= i      ---- */
    for (k = 0; k < M; k += KC) {
        const unsigned long kc = (M - k < KC) ? (M - k) : KC;
        unsigned long i0;

        for (i0 = 0; i0 < N; i0 += NB) {
            const unsigned long ib = (N - i0 < NB) ? (N - i0) : NB;
            unsigned long j0;

            for (j0 = 0; j0 <= i0; j0 += NB) {
                const unsigned long jb = (N - j0 < NB) ? (N - j0) : NB;
                unsigned long ii;

                for (ii = 0; ii < ib; ii++) {
                    const unsigned long i_ = i0 + ii;
                    const double *Ai = A + i_ * M + k;
                    double *Ci = C + i_ * N;

                    /* columns j in [j0, min(j0+jb, i_+1)) satisfy j <= i_ */
                    const unsigned long lim = i_ - j0 + 1;      /* >= 1 */
                    const unsigned long jl = (jb < lim) ? jb : lim;
                    unsigned long jj;

                    for (jj = 0; jj < jl; jj++) {
                        const double *Aj = A + (j0 + jj) * M + k;
                        double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
                        unsigned long t = 0;

                        for (; t + 3 < kc; t += 4) {
                            s0 += Ai[t]     * Aj[t];
                            s1 += Ai[t + 1] * Aj[t + 1];
                            s2 += Ai[t + 2] * Aj[t + 2];
                            s3 += Ai[t + 3] * Aj[t + 3];
                        }
                        for (; t < kc; t++)
                            s0 += Ai[t] * Aj[t];

                        Ci[j0 + jj] += alpha * ((s0 + s1) + (s2 + s3));
                    }
                }
            }
        }
    }
}
