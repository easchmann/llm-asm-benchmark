#include <math.h>

#define MM3_BLOCK 64

static void multiply_block(long n_rows, long n_inner, long n_cols,
                           double *Out, long out_stride,
                           const double *L, long l_stride,
                           const double *R, long r_stride)
{
    /* Zero the output (or the block of it) before accumulating. */
    for (long i = 0; i < n_rows; i++)
        for (long j = 0; j < n_cols; j++)
            Out[i * out_stride + j] = 0.0;

    /* i-k-j loop order: the right-hand row R[k*r_stride .. ] is streamed
       sequentially, which is cache friendly for row-major data. */
    for (long i = 0; i < n_rows; i++) {
        const double *Lrow = L + i * l_stride;
        double *Orow = Out + i * out_stride;
        for (long k = 0; k < n_inner; k++) {
            const double lik = Lrow[k];
            if (lik == 0.0)
                continue;
            const double *Rrow = R + k * r_stride;
            for (long j = 0; j < n_cols; j++)
                Orow[j] += lik * Rrow[j];
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E = A * B   (ni x nk) * (nk x nj) -> ni x nj */
    if (ni >= MM3_BLOCK && nk >= MM3_BLOCK && nj >= MM3_BLOCK) {
        /* Blocked multiply to improve cache reuse on large matrices. */
        for (long ii = 0; ii < ni; ii += MM3_BLOCK) {
            long i_end = ii + MM3_BLOCK; if (i_end > ni) i_end = ni;
            for (long kk = 0; kk < nk; kk += MM3_BLOCK) {
                long k_end = kk + MM3_BLOCK; if (k_end > nk) k_end = nk;
                for (long jj = 0; jj < nj; jj += MM3_BLOCK) {
                    long j_end = jj + MM3_BLOCK; if (j_end > nj) j_end = nj;
                    for (long i = ii; i < i_end; i++) {
                        double *Orow = E + i * nj;
                        if (kk == 0)
                            for (long j = jj; j < j_end; j++)
                                Orow[j] = 0.0;
                        const double *Lrow = A + i * nk;
                        for (long k = kk; k < k_end; k++) {
                            const double lik = Lrow[k];
                            if (lik == 0.0)
                                continue;
                            const double *Rrow = B + k * nj;
                            for (long j = jj; j < j_end; j++)
                                Orow[j] += lik * Rrow[j];
                        }
                    }
                }
            }
        }
    } else {
        multiply_block(ni, nk, nj, E, nj, A, nk, B, nj);
    }

    /* F = C * D   (nj x nm) * (nm x nl) -> nj x nl */
    multiply_block(nj, nm, nl, F, nl, C, nm, D, nl);

    /* G = E * F   (ni x nj) * (nj x nl) -> ni x nl */
    if (ni >= MM3_BLOCK && nj >= MM3_BLOCK && nl >= MM3_BLOCK) {
        for (long ii = 0; ii < ni; ii += MM3_BLOCK) {
            long i_end = ii + MM3_BLOCK; if (i_end > ni) i_end = ni;
            for (long kk = 0; kk < nj; kk += MM3_BLOCK) {
                long k_end = kk + MM3_BLOCK; if (k_end > nj) k_end = nj;
                for (long jj = 0; jj < nl; jj += MM3_BLOCK) {
                    long j_end = jj + MM3_BLOCK; if (j_end > nl) j_end = nl;
                    for (long i = ii; i < i_end; i++) {
                        double *Orow = G + i * nl;
                        if (kk == 0)
                            for (long j = jj; j < j_end; j++)
                                Orow[j] = 0.0;
                        const double *Lrow = E + i * nj;
                        for (long k = kk; k < k_end; k++) {
                            const double lik = Lrow[k];
                            if (lik == 0.0)
                                continue;
                            const double *Rrow = F + k * nl;
                            for (long j = jj; j < j_end; j++)
                                Orow[j] += lik * Rrow[j];
                        }
                    }
                }
            }
        }
    } else {
        multiply_block(ni, nj, nl, G, nl, E, nj, F, nl);
    }
}
