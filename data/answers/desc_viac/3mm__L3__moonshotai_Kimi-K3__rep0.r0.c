/*
 * mm3: G = (A * B) * (C * D)
 *
 *   A: ni x nk, B: nk x nj  ->  E = A*B is ni x nj
 *   C: nj x nm, D: nm x nl  ->  F = C*D is nj x nl
 *   G = E*F is ni x nl
 *
 * All matrices are stored row-major.  E and F are used as scratch.
 * The loops use the i-k-j ordering so that the innermost loop walks
 * contiguous memory, which gives gcc good vectorization without any
 * intrinsics or inline assembly.
 */

void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
{
    /* The caller guarantees that no two arrays overlap. */
    double       *restrict e = E;
    const double *restrict a = A;
    const double *restrict b = B;
    double       *restrict f = F;
    const double *restrict c = C;
    const double *restrict d = D;
    double       *restrict g = G;

    /* E = A * B : (ni x nk) * (nk x nj) */
    for (long i = 0; i < ni; ++i) {
        double       *restrict ei = e + i * nj;
        const double *restrict ai = a + i * nk;

        for (long j = 0; j < nj; ++j)
            ei[j] = 0.0;

        for (long k = 0; k < nk; ++k) {
            const double aik = ai[k];
            const double *restrict bk = b + k * nj;
            for (long j = 0; j < nj; ++j)
                ei[j] += aik * bk[j];
        }
    }

    /* F = C * D : (nj x nm) * (nm x nl) */
    for (long i = 0; i < nj; ++i) {
        double       *restrict fi = f + i * nl;
        const double *restrict ci = c + i * nm;

        for (long j = 0; j < nl; ++j)
            fi[j] = 0.0;

        for (long k = 0; k < nm; ++k) {
            const double cik = ci[k];
            const double *restrict dk = d + k * nl;
            for (long j = 0; j < nl; ++j)
                fi[j] += cik * dk[j];
        }
    }

    /* G = E * F : (ni x nj) * (nj x nl) */
    for (long i = 0; i < ni; ++i) {
        double       *restrict gi = g + i * nl;
        const double *restrict ei = e + i * nj;

        for (long j = 0; j < nl; ++j)
            gi[j] = 0.0;

        for (long k = 0; k < nj; ++k) {
            const double eik = ei[k];
            const double *restrict fk = f + k * nl;
            for (long j = 0; j < nl; ++j)
                gi[j] += eik * fk[j];
        }
    }
}
