/* Library baselines of the performance runs: an entry point with the kernel's C signature that
 * computes the same result with OpenBLAS (serial build; CBLAS row-major, and its LAPACK for cholesky
 * and lu).  Select the kernel with
 * -DK_<kernel>; link with -l:libopenblas.so.0.  Kernels that are a sequence of BLAS operations
 * (gemver, atax, 2mm, ...) call them in the order of ref.c; trmv copies x to y first because
 * dtrmv works in place. */
#include <cblas.h>

#define R CblasRowMajor
#define N CblasNoTrans
#define T CblasTrans

#ifdef K_gemm
void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
{
    cblas_dgemm(R, N, N, ni, nj, nk, alpha, A, nk, B, nj, beta, C, nj);
}
#endif

#ifdef K_syrk
void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    cblas_dsyrk(R, CblasLower, N, n, m, alpha, A, m, beta, C, n);
}
#endif

#ifdef K_trmm
void trmm(long m, long n, double alpha, const double *A, double *B)
{
    cblas_dtrmm(R, CblasLeft, CblasLower, T, CblasUnit, m, n, alpha, A, m, B, n);
}
#endif

#ifdef K_trmv
void trmv(long n, const double *L, const double *x, double *y)
{
    cblas_dcopy(n, x, 1, y, 1);
    cblas_dtrmv(R, CblasLower, N, CblasNonUnit, n, L, n, y, 1);
}
#endif

#ifdef K_gemver
void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2,
            const double *v2, double *w, double *x, const double *y, const double *z)
{
    cblas_dger(R, n, n, 1.0, u1, 1, v1, 1, A, n);
    cblas_dger(R, n, n, 1.0, u2, 1, v2, 1, A, n);
    cblas_dgemv(R, T, n, n, beta, A, n, y, 1, 1.0, x, 1);
    cblas_daxpy(n, 1.0, z, 1, x, 1);
    cblas_dgemv(R, N, n, n, alpha, A, n, x, 1, 1.0, w, 1);
}
#endif

#ifdef K_dot
double dot(long n, const double *x, const double *y)
{
    return cblas_ddot(n, x, 1, y, 1);
}
#endif

#ifdef K_axpy
void axpy(long n, double a, const double *x, double *y)
{
    cblas_daxpy(n, a, x, 1, y, 1);
}
#endif

#ifdef K_nrm2
double nrm2(long n, const double *x)
{
    return cblas_dnrm2(n, x, 1);
}
#endif

#ifdef K_scal
void scal(long n, double a, double *x)
{
    cblas_dscal(n, a, x, 1);
}
#endif

#ifdef K_atax
void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    cblas_dgemv(R, N, m, n, 1.0, A, n, x, 1, 0.0, tmp, 1);
    cblas_dgemv(R, T, m, n, 1.0, A, n, tmp, 1, 0.0, y, 1);
}
#endif

#ifdef K_bicg
void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
{
    cblas_dgemv(R, T, n, m, 1.0, A, m, r, 1, 0.0, s, 1);
    cblas_dgemv(R, N, n, m, 1.0, A, m, p, 1, 0.0, q, 1);
}
#endif

#ifdef K_gesummv
void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x,
             double *y)
{
    cblas_dgemv(R, N, n, n, 1.0, A, n, x, 1, 0.0, tmp, 1);
    cblas_dgemv(R, N, n, n, beta, B, n, x, 1, 0.0, y, 1);
    cblas_daxpy(n, alpha, tmp, 1, y, 1);
}
#endif

#ifdef K_mvt
void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    cblas_dgemv(R, N, n, n, 1.0, A, n, y_1, 1, 1.0, x1, 1);
    cblas_dgemv(R, T, n, n, 1.0, A, n, y_2, 1, 1.0, x2, 1);
}
#endif

#ifdef K_2mm
void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A,
         const double *B, const double *C, double *D)
{
    cblas_dgemm(R, N, N, ni, nj, nk, alpha, A, nk, B, nj, 0.0, tmp, nj);
    cblas_dgemm(R, N, N, ni, nl, nj, 1.0, tmp, nj, C, nl, beta, D, nl);
}
#endif

#ifdef K_3mm
void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F,
         const double *C, const double *D, double *G)
{
    cblas_dgemm(R, N, N, ni, nj, nk, 1.0, A, nk, B, nj, 0.0, E, nj);
    cblas_dgemm(R, N, N, nj, nl, nm, 1.0, C, nm, D, nl, 0.0, F, nl);
    cblas_dgemm(R, N, N, ni, nl, nj, 1.0, E, nj, F, nl, 0.0, G, nl);
}
#endif

/* LAPACK in OpenBLAS (32-bit integers; the trailing length is gfortran's hidden string length) */
#include <stddef.h>
#include <stdlib.h>
void dpotrf_(const char *uplo, const int *n, double *a, const int *lda, int *info, size_t uplo_len);
void dgetrf_(const int *m, const int *n, double *a, const int *lda, int *ipiv, int *info);

#ifdef K_cholesky
/* the row-major lower triangle is the column-major upper triangle: dpotrf 'U' works on A in place */
long cholesky(long n, double *A)
{
    int m = n, info;
    dpotrf_("U", &m, A, &m, &info, 1);
    return info;
}
#endif

#ifdef K_lu
/* dgetrf pivots rows of a column-major matrix: A is transposed into a buffer kept between calls and
 * back (two O(n^2) copies, included in the time) */
long lu(long n, double *A, long *ipiv)
{
    static double *t;
    static int *piv;
    static long size;
    if (n > size) {
        free(t), free(piv);
        t = malloc(n * n * sizeof *t), piv = malloc(n * sizeof *piv);
        size = n;
    }
    for (long i = 0; i < n; i++)
        for (long j = 0; j < n; j++)
            t[j * n + i] = A[i * n + j];
    int m = n, info;
    dgetrf_(&m, &m, t, &m, piv, &info);
    for (long i = 0; i < n; i++)
        for (long j = 0; j < n; j++)
            A[i * n + j] = t[j * n + i];
    for (long k = 0; k < n; k++)
        ipiv[k] = piv[k] - 1;
    return info;
}
#endif
