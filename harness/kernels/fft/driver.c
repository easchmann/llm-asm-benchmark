#include "numlib.h"

void fft(long n, const double *tw, const double *x, double *y);
void ref_fft(long n, const double *tw, const double *x, double *y);

#ifdef HELDOUT
static const long SIZES[] = {32, 128, 512, 2048, 4096, 8192, 16384};
#else
static const long SIZES[] = {1, 2, 4, 8, 16, 64, 256, 1024};
#endif

int main(void)
{
    for (unsigned s = 0; s < sizeof SIZES / sizeof *SIZES; s++) {
        long n = SIZES[s];
        unsigned seed = 9100 + s + SEED_SALT;
        char label[48];
        snprintf(label, sizeof label, "n%ld", n);
        begin(label);

        double *tw = vec(n), *x = vec(2 * n), *y = vec(2 * n);
        twiddles(tw, n);
        fill(x, 2 * n, &seed);
        fill(y, 2 * n, &seed);
        double *tw0 = copy(tw, n), *x0 = copy(x, 2 * n), *y_ref = copy(y, 2 * n);

        ref_fft(n, tw0, x0, y_ref);
        ABI_CALL(fft, n, tw, x, y);
        expect_abi();

        expect_normwise("y", y, y_ref, 2 * n);
        expect_unchanged("tw", tw, tw0, n);
        expect_unchanged("x", x, x0, 2 * n);
        expect_guards("tw", tw, n);
        expect_guards("x", x, 2 * n);
        expect_guards("y", y, 2 * n);
        end();

        vec_free(tw); vec_free(x); vec_free(y);
        vec_free(tw0); vec_free(x0); vec_free(y_ref);
    }
    return failed_sizes;
}
