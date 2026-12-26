#include "check.h"

double nrm2(long n, const double *x);
double ref_nrm2(long n, const double *x);

#ifdef HELDOUT
static const long SIZES[] = {2, 3, 5, 8, 17, 31, 64, 129, 257, 1021, 4097, 65537, 1000003};
#else
static const long SIZES[] = {1, 7, 33, 1001};
#endif

int main(void)
{
    for (unsigned s = 0; s < sizeof SIZES / sizeof *SIZES; s++) {
        long n = SIZES[s];
        unsigned seed = 9200 + s + SEED_SALT;
        char label[32];
        snprintf(label, sizeof label, "%ld", n);
        begin(label);

        double *x = vec(n);
        fill(x, n, &seed);
        double *x0 = copy(x, n);

        double want = ref_nrm2(n, x0);
        double got = ABI_CALL(nrm2, n, x);
        expect_abi();

        expect_close("return value", &got, &want, 1);
        expect_unchanged("x", x, x0, n);
        expect_guards("x", x, n);
        end();

        vec_free(x); vec_free(x0);
    }
    return failed_sizes;
}
