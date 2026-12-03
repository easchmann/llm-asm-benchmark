/* Transformed-C control for 2mm, stronger variant: i-k-j order (as xform.c) plus 4-way unroll-and-jam of i, so
   that each loaded row element of B (C) feeds four rows of tmp (D). Same summation order per element as ref.c,
   bit-identical. No intrinsics. */
static void mm_acc(long ni, long nj, long nk, double alpha, double *restrict X, const double *restrict P,
                   const double *restrict Q)
{
    /* X (ni x nj) += (alpha * P (ni x nk)) * Q (nk x nj), k ascending for every element */
    long i = 0;
    for (; i + 4 <= ni; i += 4) {
        double *x0 = X + i * nj, *x1 = x0 + nj, *x2 = x1 + nj, *x3 = x2 + nj;
        for (long k = 0; k < nk; k++) {
            double a0 = alpha * P[i * nk + k], a1 = alpha * P[(i + 1) * nk + k];
            double a2 = alpha * P[(i + 2) * nk + k], a3 = alpha * P[(i + 3) * nk + k];
            const double *q = Q + k * nj;
            for (long j = 0; j < nj; j++) {
                double b = q[j];
                x0[j] += a0 * b;
                x1[j] += a1 * b;
                x2[j] += a2 * b;
                x3[j] += a3 * b;
            }
        }
    }
    for (; i < ni; i++) {
        double *x = X + i * nj;
        for (long k = 0; k < nk; k++) {
            double a = alpha * P[i * nk + k];
            const double *q = Q + k * nj;
            for (long j = 0; j < nj; j++)
                x[j] += a * q[j];
        }
    }
}

void ref_2mm(long ni, long nj, long nk, long nl, double alpha, double beta, double *restrict tmp,
             const double *restrict A, const double *restrict B, const double *restrict C, double *restrict D)
{
    for (long i = 0; i < ni * nj; i++)
        tmp[i] = 0.0;
    mm_acc(ni, nj, nk, alpha, tmp, A, B);
    for (long i = 0; i < ni * nl; i++)
        D[i] *= beta;
    mm_acc(ni, nl, nj, 1.0, D, tmp, C);
}
