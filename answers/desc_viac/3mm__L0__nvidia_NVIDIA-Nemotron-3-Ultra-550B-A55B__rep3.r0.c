#include <math.h>

#define BLOCK_SIZE 32

static void matmul_blocked(long M, long N, long K,
                           double *restrict C,
                           const double *restrict A,
                           const double *restrict B)
{
    for (long i = 0; i < M; i += BLOCK_SIZE) {
        long i_max = i + BLOCK_SIZE;
        if (i_max > M) i_max = M;
        for (long k = 0; k < K; k += BLOCK_SIZE) {
            long k_max = k + BLOCK_SIZE;
            if (k_max > K) k_max = K;
            for (long j = 0; j < N; j += BLOCK_SIZE) {
                long j_max = j + BLOCK_SIZE;
                if (j_max > N) j_max = N;
                for (long ii = i; ii < i_max; ++ii) {
                    for (long kk = k; kk < k_max; ++kk) {
                        double a = A[ii * K + kk];
                        for (long jj = j; jj < j_max; ++jj) {
                            C[ii * N + jj] += a * B[kk * N + jj];
                        }
                    }
                }
            }
        }
    }
}

void mm3(long ni, long nj, long nk, long nl, long nm,
         double *E, const double *A, const double *B,
         double *F, const double *C, const double *D,
         double *G)
{
    /* E = A * B   (ni x nk) * (nk x nj) -> (ni x nj) */
    for (long i = 0; i < ni * nj; ++i) E[i] = 0.0;
    matmul_blocked(ni, nj, nk, E, A, B);

    /* F = C * D   (nj x nm) * (nm x nl) -> (nj x nl) */
    for (long i = 0; i < nj * nl; ++i) F[i] = 0.0;
    matmul_blocked(nj, nl, nm, F, C, D);

    /* G = E * F   (ni x nj) * (nj x nl) -> (ni x nl) */
    for (long i = 0; i < ni * nl; ++i) G[i] = 0.0;
    matmul_blocked(ni, nl, nj, G, E, F);
}
