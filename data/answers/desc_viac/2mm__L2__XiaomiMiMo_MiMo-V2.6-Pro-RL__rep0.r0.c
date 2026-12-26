/* mm2: D = alpha * A * B * C + beta * D
 *
 * A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (scratch),
 * all stored row-major: element (i, j) of a matrix with c columns is at
 * index i*c + j.
 *
 * The intermediate product tmp = alpha * (A * B) is formed first, then
 * D = tmp * C + beta * D is accumulated.
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp,
         const double *A, const double *B, const double *C,
         double *D)
{
    /* Blocking factors chosen for cache friendliness; the reduction order
       inside each dot product is always strictly ascending, so the result
       is the same as the naive triple loop. */
    const long BI = 64;
    const long BJ = 64;
    const long BL = 64;

    long i0, j0, l0, i, j, k, l;

    /* ---- tmp = alpha * (A * B),  tmp is ni x nj ---- */
    for (i0 = 0; i0 < ni; i0 += BI) {
        long i_end = i0 + BI;
        if (i_end > ni) i_end = ni;

        for (j0 = 0; j0 < nj; j0 += BJ) {
            long j_end = j0 + BJ;
            if (j_end > nj) j_end = nj;

            for (i = i0; i < i_end; ++i) {
                const double *a_row = A + (size_t)i * (size_t)nk;
                double *t_row = tmp + (size_t)i * (size_t)nj + (size_t)j0;

                for (j = j0; j < j_end; ++j) {
                    const double *b_col = B + (size_t)j; /* B[k][j] */
                    double sum = 0.0;

                    for (k = 0; k < nk; ++k) {
                        sum += a_row[k] * b_col[(size_t)k * (size_t)nj];
                    }
                    t_row[j - j0] = alpha * sum;
                }
            }
        }
    }

    /* ---- D = tmp * C + beta * D,  D is ni x nl ---- */
    for (i0 = 0; i0 < ni; i0 += BI) {
        long i_end = i0 + BI;
        if (i_end > ni) i_end = ni;

        for (l0 = 0; l0 < nl; l0 += BL) {
            long l_end = l0 + BL;
            if (l_end > nl) l_end = nl;

            for (i = i0; i < i_end; ++i) {
                const double *t_row = tmp + (size_t)i * (size_t)nj;
                double *d_row = D + (size_t)i * (size_t)nl;

                for (l = l0; l < l_end; ++l) {
                    const double *c_col = C + (size_t)l; /* C[j][l] */
                    double sum = 0.0;

                    for (j = 0; j < nj; ++j) {
                        sum += t_row[j] * c_col[(size_t)j * (size_t)nl];
                    }
                    d_row[l] = sum + beta * d_row[l];
                }
            }
        }
    }
}
