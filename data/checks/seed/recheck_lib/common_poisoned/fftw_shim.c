/* Library baseline of fft: FFTW 3 (double, /lib64/libfftw3.so.3; no headers installed, so the few
 * declarations are written out).  The plan is made with FFTW_MEASURE on buffers of the same
 * alignment, once per n, outside the timed calls (bench.h checks before it times); each call runs it
 * on x and y with the new-array interface.  FFTW uses its own twiddle factors, so tw is not read.
 * Select the kernel with -DK_fft; link with -l:libfftw3.so.3. */
#include <stddef.h>

typedef double fftw_complex[2];
typedef struct fftw_plan_s *fftw_plan;
fftw_plan fftw_plan_dft_1d(int n, fftw_complex *in, fftw_complex *out, int sign, unsigned flags);
void fftw_execute_dft(const fftw_plan p, fftw_complex *in, fftw_complex *out);
void *fftw_malloc(size_t n);
void fftw_free(void *p);
int fftw_alignment_of(double *p);
#define FFTW_FORWARD (-1)
#define FFTW_MEASURE (0U)
#define FFTW_UNALIGNED (1U << 1)
#define FFTW_PRESERVE_INPUT (1U << 4)

#ifdef K_fft
void fft(long n, const double *tw, const double *x, double *y)
{
    static fftw_plan plan;
    static long planned;
    static int aligned;
    (void)tw;
    int same = fftw_alignment_of((double *)x) == 0 && fftw_alignment_of(y) == 0;
    if (n != planned || same != aligned) {
        fftw_complex *in = fftw_malloc(n * sizeof *in), *out = fftw_malloc(n * sizeof *out);
        plan = fftw_plan_dft_1d(n, in, out, FFTW_FORWARD, FFTW_MEASURE | FFTW_PRESERVE_INPUT | (same ? 0 : FFTW_UNALIGNED));
        fftw_free(in), fftw_free(out);
        planned = n, aligned = same;
    }
    fftw_execute_dft(plan, (fftw_complex *)x, (fftw_complex *)y);
}
#endif
