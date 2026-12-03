/* Transformed-C control for gemm (contrast): ref.c is already in i-k-j order with a contiguous innermost loop, so
   the only changes are restrict and hoisting alpha*A[i][k]. Bit-identical to ref.c. No intrinsics. */
void ref_gemm(long ni, long nj, long nk, double alpha, double beta, double *restrict C, const double *restrict A,
              const double *restrict B)
{
    for (long i = 0; i < ni; i++) {
        double *c = C + i * nj;
        for (long j = 0; j < nj; j++)
            c[j] *= beta;
        for (long k = 0; k < nk; k++) {
            double a = alpha * A[i * nk + k];
            const double *b = B + k * nj;
            for (long j = 0; j < nj; j++)
                c[j] += a * b[j];
        }
    }
}
