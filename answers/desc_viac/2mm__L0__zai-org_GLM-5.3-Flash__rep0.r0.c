#include <stddef.h>

void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
{
    /* tmp = alpha * A * B  (ni x nk) * (nk x nj) -> (ni x nj) */
    for (long i = 0; i < ni; i++) {
        const double *Ai = A + (size_t)i * (size_t)nk;
        double *Tmi = tmp + (size_t)i * (size_t)nj;
        /* zero out the destination row */
        for (long j = 0; j < nj; j++)
            Tmi[j] = 0.0;
        for (long k = 0; k < nk; k++) {
            const double a_ik = alpha * Ai[k];
            const double *Bk = B + (size_t)k * (size_t)nj;
            for (long j = 0; j < nj; j++)
                Tmi[j] += a_ik * Bk[j];
        }
    }

    /* D = beta * D + tmp * C  (ni x nj) * (nj x nl) -> (ni x nl) */
    for (long i = 0; i < ni; i++) {
        const double *Tmi = tmp + (size_t)i * (size_t)nj;
        double *Di = D + (size_t)i * (size_t)nl;
        for (long j = 0; j < nl; j++)
            Di[j] *= beta;
        for (long k = 0; k < nj; k++) {
            const double t_ik = Tmi[k];
            const double *Ck = C + (size_t)k * (size_t)nl;
            for (long j = 0; j < nl; j++)
                Di[j] += t_ik * Ck[j];
        }
    }
}
