/* 3MM: G = (A B)(C D)
 *
 * Row-major layout throughout:
 *   A is ni x nk, B is nk x nj, C is nj x nm, D is nm x nl,
 *   E is ni x nj (scratch), F is nj x nl (scratch), G is ni x nl (output).
 */

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* Use restrict-qualified locals so the compiler knows the
       arrays cannot alias each other. */
    double       *restrict Er = E;
    double       *restrict Fr = F;
    double       *restrict Gr = G;
    const double *restrict Ar = A;
    const double *restrict Br = B;
    const double *restrict Cr = C;
    const double *restrict Dr = D;

    long i, j, k, l, m;

    /* E = A B  (ni x nj) */
    for (i = 0; i < ni; ++i) {
        double *restrict Erow = Er + i * nj;
        const double *restrict Arow = Ar + i * nk;
        for (j = 0; j < nj; ++j)
            Erow[j] = 0.0;
        for (k = 0; k < nk; ++k) {
            const double a = Arow[k];
            const double *restrict Brow = Br + k * nj;
            for (j = 0; j < nj; ++j)
                Erow[j] += a * Brow[j];
        }
    }

    /* F = C D  (nj x nl) */
    for (j = 0; j < nj; ++j) {
        double *restrict Frow = Fr + j * nl;
        const double *restrict Crow = Cr + j * nm;
        for (l = 0; l < nl; ++l)
            Frow[l] = 0.0;
        for (m = 0; m < nm; ++m) {
            const double c = Crow[m];
            const double *restrict Drow = Dr + m * nl;
            for (l = 0; l < nl; ++l)
                Frow[l] += c * Drow[l];
        }
    }

    /* G = E F  (ni x nl) */
    for (i = 0; i < ni; ++i) {
        double *restrict Grow = Gr + i * nl;
        const double *restrict Erow = Er + i * nj;
        for (l = 0; l < nl; ++l)
            Grow[l] = 0.0;
        for (j = 0; j < nj; ++j) {
            const double e = Erow[j];
            const double *restrict Frow = Fr + j * nl;
            for (l = 0; l < nl; ++l)
                Grow[l] += e * Frow[l];
        }
    }
}
