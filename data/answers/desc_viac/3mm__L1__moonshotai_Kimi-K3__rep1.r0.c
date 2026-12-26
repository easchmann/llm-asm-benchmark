/* mm3: chained matrix multiplication
 *
 *   E (ni x nj) <- A (ni x nk) * B (nk x nj)
 *   F (nj x nl) <- C (nj x nm) * D (nm x nl)
 *   G (ni x nl) <- E (ni x nj) * F (nj x nl)
 *
 * All matrices are stored row-major: element (i, j) of a matrix with
 * c columns is at index i*c + j.
 *
 * The loops use i-k-j ordering so that the innermost loop walks both
 * arrays with unit stride, which is cache-friendly and auto-vectorizable.
 * G, E and F are fully overwritten (their prior contents are never read).
 */

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E = A * B : (ni x nk) * (nk x nj) -> (ni x nj) */
    for (long i = 0; i < ni; ++i) {
        double *restrict er = E + i * nj;
        for (long j = 0; j < nj; ++j)
            er[j] = 0.0;
        for (long k = 0; k < nk; ++k) {
            const double a = A[i * nk + k];
            const double *restrict br = B + k * nj;
            for (long j = 0; j < nj; ++j)
                er[j] += a * br[j];
        }
    }

    /* F = C * D : (nj x nm) * (nm x nl) -> (nj x nl) */
    for (long i = 0; i < nj; ++i) {
        double *restrict fr = F + i * nl;
        for (long j = 0; j < nl; ++j)
            fr[j] = 0.0;
        for (long k = 0; k < nm; ++k) {
            const double c = C[i * nm + k];
            const double *restrict dr = D + k * nl;
            for (long j = 0; j < nl; ++j)
                fr[j] += c * dr[j];
        }
    }

    /* G = E * F : (ni x nj) * (nj x nl) -> (ni x nl) */
    for (long i = 0; i < ni; ++i) {
        double *restrict gr = G + i * nl;
        for (long j = 0; j < nl; ++j)
            gr[j] = 0.0;
        for (long k = 0; k < nj; ++k) {
            const double e = E[i * nj + k];
            const double *restrict fr = F + k * nl;
            for (long j = 0; j < nl; ++j)
                gr[j] += e * fr[j];
        }
    }
}
