/* Transformed-C control for 2mm: the Polybench i-j-k nests interchanged to i-k-j, so that the innermost loop runs
   over contiguous rows of B, C, tmp and D. Each element still sums its k terms in the same order, and every term is
   computed as in ref.c, so the result is bit-identical. No intrinsics, no reassociation. */
void ref_2mm(long ni, long nj, long nk, long nl, double alpha, double beta, double *restrict tmp,
             const double *restrict A, const double *restrict B, const double *restrict C, double *restrict D)
{
    for (long i = 0; i < ni; i++) {
        double *t = tmp + i * nj;
        for (long j = 0; j < nj; j++)
            t[j] = 0.0;
        for (long k = 0; k < nk; k++) {
            double a = alpha * A[i * nk + k];
            const double *b = B + k * nj;
            for (long j = 0; j < nj; j++)
                t[j] += a * b[j];
        }
    }
    for (long i = 0; i < ni; i++) {
        double *d = D + i * nl;
        for (long j = 0; j < nl; j++)
            d[j] *= beta;
        for (long k = 0; k < nj; k++) {
            double t = tmp[i * nj + k];
            const double *c = C + k * nl;
            for (long j = 0; j < nl; j++)
                d[j] += t * c[j];
        }
    }
}
