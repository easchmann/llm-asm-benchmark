/* mm2: tmp = alpha * A * B; D = tmp * C + beta * D
 *
 * A is ni x nk, B is nk x nj, C is nj x nl, D is ni x nl,
 * tmp is ni x nj, all row-major. D is updated in place from
 * its initial values.
 */

void mm2(long ni, long nj, long nk, long nl,
         double alpha, double beta,
         double *tmp, const double *A, const double *B,
         const double *C, double *D)
{
    /* tmp(i,j) = alpha * sum_k A(i,k) * B(k,j) */
    for (long i = 0; i < ni; i++) {
        for (long j = 0; j < nj; j++) {
            double sum = 0.0;
            for (long k = 0; k < nk; k++)
                sum += A[i * nk + k] * B[k * nj + j];
            tmp[i * nj + j] = alpha * sum;
        }
    }

    /* D(i,l) = beta * D(i,l) + sum_j tmp(i,j) * C(j,l) */
    for (long i = 0; i < ni; i++) {
        for (long l = 0; l < nl; l++) {
            double sum = beta * D[i * nl + l];
            for (long j = 0; j < nj; j++)
                sum += tmp[i * nj + j] * C[j * nl + l];
            D[i * nl + l] = sum;
        }
    }
}
