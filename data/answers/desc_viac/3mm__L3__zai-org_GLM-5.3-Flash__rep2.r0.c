/* call-id: 517919 */

/*
 * mm3 computes G = (A * B) * (C * D), using E and F as scratch space
 * for the two intermediate products:
 *
 *   E = A * B   : (ni x nk) * (nk x nj) -> ni x nj
 *   F = C * D   : (nj x nm) * (nm x nl) -> nj x nl
 *   G = E * F   : (ni x nj) * (nj x nl) -> ni x nl
 *
 * All matrices are stored row-major: element (i, j) of a matrix with
 * c columns is at index i*c + j.
 *
 * The loops are ordered so that all array accesses stream along rows
 * (the innermost loop walks a contiguous row), which keeps the access
 * patterns cache-friendly on x86-64 without any SIMD or inline asm.
 */
void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D, double *G)
{
    long i, j, k, l, m;

    /* E = A * B, an ni x nj product. Zero E first, then accumulate
       row-wise: for each row i of A, scale rows of B and add into E. */
    for (i = 0; i < ni; i++) {
        double *Erow = E + i * nj;
        for (j = 0; j < nj; j++)
            Erow[j] = 0.0;
        for (k = 0; k < nk; k++) {
            const double a = A[i * nk + k];
            const double *Brow = B + k * nj;
            for (j = 0; j < nj; j++)
                Erow[j] += a * Brow[j];
        }
    }

    /* F = C * D, an nj x nl product. Zero F first, then accumulate
       row-wise: for each row j of C, scale rows of D and add into F. */
    for (j = 0; j < nj; j++) {
        double *Frow = F + j * nl;
        for (l = 0; l < nl; l++)
            Frow[l] = 0.0;
        for (m = 0; m < nm; m++) {
            const double c = C[j * nm + m];
            const double *Drow = D + m * nl;
            for (l = 0; l < nl; l++)
                Frow[l] += c * Drow[l];
        }
    }

    /* G = E * F, an ni x nl product with contraction over nj. Output
       only, so G can simply be written. Accumulate row-wise over E:
       for each row i of G, scale rows of F by E[i][j] and add in. */
    for (i = 0; i < ni; i++) {
        double *Grow = G + i * nl;
        for (l = 0; l < nl; l++)
            Grow[l] = 0.0;
        for (j = 0; j < nj; j++) {
            const double e = E[i * nj + j];
            const double *Frow = F + j * nl;
            for (l = 0; l < nl; l++)
                Grow[l] += e * Frow[l];
        }
    }
}
