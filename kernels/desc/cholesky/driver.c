#include "numlib.h"

long cholesky(long n, double *A);
long ref_cholesky(long n, double *A);

/* fail_at >= 0: the matrix is positive definite up to order fail_at, then A[fail_at][fail_at] is
 * replaced by diag, so the leading minor of order fail_at + 1 is not positive definite */
#ifdef HELDOUT
static const struct {
    long n, fail_at;
    double diag;
} CASES[] = {{4, -1, 0}, {6, -1, 0}, {7, -1, 0}, {8, -1, 0}, {13, -1, 0}, {31, -1, 0}, {33, -1, 0}, {65, -1, 0}, {129, -1, 0}, {257, -1, 0}, {512, -1, 0}, {2, 1, -1.0}, {7, 0, -5.0}, {16, 15, 0.0}, {33, 20, -100.0}, {5, 0, 0.0}, {33, 0, 0.0}};
#else
static const struct {
    long n, fail_at;
    double diag;
} CASES[] = {{1, -1, 0}, {2, -1, 0}, {3, -1, 0}, {5, -1, 0}, {17, -1, 0}, {64, -1, 0}, {200, -1, 0},
             {1, 0, 0.0}, {4, 2, -100.0}, {9, 8, -100.0}};
#endif

int main(void)
{
    for (unsigned s = 0; s < sizeof CASES / sizeof *CASES; s++) {
        long n = CASES[s].n, k = CASES[s].fail_at;
        unsigned seed = 9200 + s + SEED_SALT;
        char label[48];
        snprintf(label, sizeof label, k < 0 ? "n%ld" : "n%ld_not_positive_definite_at_%ld", n, k);
        begin(label);

        double *A = vec(n * n);
        spd(A, n, &seed);
        if (k >= 0)
            A[k * n + k] = CASES[s].diag;
        double *A0 = copy(A, n * n), *A_ref = copy(A, n * n);

        long want = ref_cholesky(n, A_ref);
        long got = ABI_CALL(cholesky, n, A);
        expect_abi();

        if (got != want)
            fail("return value %ld, expected %ld", got, want);
        if (want == 0) {
            double *L = vec(n * n), *L_ref = vec(n * n);
            for (long i = 0; i < n * n; i++) {
                L[i] = i / n >= i % n ? A[i] : 0;
                L_ref[i] = i / n >= i % n ? A_ref[i] : 0;
            }
            expect_normwise("lower triangle of A", L, L_ref, n * n);
            vec_free(L); vec_free(L_ref);
        }
        for (long i = 0; i < n * n; i++)
            if (i / n < i % n && memcmp(&A[i], &A0[i], sizeof *A)) {
                fail("A: strictly upper triangle was modified, first at A(%ld, %ld)", i / n, i % n);
                break;
            }
        expect_guards("A", A, n * n);
        end();

        vec_free(A); vec_free(A0); vec_free(A_ref);
    }
    return failed_sizes;
}
