#include "check.h"

void jacobi1d(long tsteps, long n, double *A, double *B);
void ref_jacobi1d(long tsteps, long n, double *A, double *B);

#ifdef HELDOUT
static const long SIZES[][2] = {{1, 4}, {2, 6}, {3, 8}, {4, 17}, {7, 65}, {2, 1027}, {10, 4099}, {3, 65537}, {5, 1000003}};
#else
static const long SIZES[][2] = {{1, 3}, {2, 7}, {3, 64}, {5, 500}};
#endif

int main(void)
{
    for (unsigned s = 0; s < sizeof SIZES / sizeof *SIZES; s++) {
        long tsteps = SIZES[s][0], n = SIZES[s][1];
        long cells = n;
        unsigned seed = 9700 + s + SEED_SALT;
        char label[48];
        snprintf(label, sizeof label, "t%ld_n%ld", tsteps, n);
        begin(label);

        double *A = vec(cells), *B = vec(cells);
        fill(A, cells, &seed);
        fill(B, cells, &seed);
        double *A_ref = copy(A, cells), *B_ref = copy(B, cells);

        ref_jacobi1d(tsteps, n, A_ref, B_ref);
        ABI_CALL(jacobi1d, tsteps, n, A, B);
        expect_abi();

        expect_close("A", A, A_ref, cells);
        expect_close("B", B, B_ref, cells);
        expect_guards("A", A, cells);
        expect_guards("B", B, cells);
        end();

        vec_free(A); vec_free(B); vec_free(A_ref); vec_free(B_ref);
    }
    return failed_sizes;
}
