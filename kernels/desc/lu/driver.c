#include "numlib.h"

long lu(long n, double *A, long *ipiv);
long ref_lu(long n, double *A, long *ipiv);

/* zero_col >= 0: that column of A is all zeros, so its pivot is exactly zero */
#ifdef HELDOUT
static const struct {
    long n, zero_col;
} CASES[] = {{4, -1}, {6, -1}, {7, -1}, {8, -1}, {13, -1}, {31, -1}, {33, -1}, {65, -1}, {129, -1}, {257, -1}, {512, -1}, {2, 0}, {7, 6}, {16, 3}, {33, 32}, {33, 0}};
#else
static const struct {
    long n, zero_col;
} CASES[] = {{1, -1}, {2, -1}, {3, -1}, {5, -1}, {17, -1}, {64, -1}, {200, -1}, {1, 0}, {6, 2}, {9, 8}};
#endif

int main(void)
{
    for (unsigned s = 0; s < sizeof CASES / sizeof *CASES; s++) {
        long n = CASES[s].n, z = CASES[s].zero_col;
        char label[48];
        snprintf(label, sizeof label, z < 0 ? "n%ld" : "n%ld_zero_column_%ld", n, z);
        begin(label);

        /* a random matrix whose pivot rows do not change under a 1e-10 perturbation, so that rounding
           differences cannot change the pivots */
        double *A = vec(n * n), *A_ref = vec(n * n);
        long *ipiv = ivec(n), *ipiv_ref = ivec(n), *ipiv_again = ivec(n), want = 0;
        int regen = 0, ok = 0;
        for (; regen < MAX_REGEN && !ok; regen += !ok) {
            unsigned seed = 9300 + 100 * s + regen + SEED_SALT;
            fill(A, n * n, &seed);
            if (z >= 0)
                for (long i = 0; i < n; i++)
                    A[i * n + z] = 0;
            memcpy(A_ref, A, n * n * sizeof *A);
            want = ref_lu(n, A_ref, ipiv_ref);
            double *Ax = perturbed(A, n * n, &seed);
            ok = ref_lu(n, Ax, ipiv_again) == want && !memcmp(ipiv_again, ipiv_ref, n * sizeof *ipiv);
            vec_free(Ax);
        }
        if (!ok)
            fail("no input with stable pivots in %d seeds", regen + 1);
        ifill(ipiv, n, &(unsigned){1}, -5, 5);

        long got = ABI_CALL(lu, n, A, ipiv);
        expect_abi();

        if (got != want)
            fail("return value %ld, expected %ld", got, want);
        expect_equal("ipiv", ipiv, ipiv_ref, n);
        expect_normwise("A", A, A_ref, n * n);
        expect_guards("A", A, n * n);
        expect_guards("ipiv", (double *)ipiv, n);
        end();

        vec_free(A); vec_free(A_ref);
        ivec_free(ipiv); ivec_free(ipiv_ref); ivec_free(ipiv_again);
    }
    return failed_sizes;
}
