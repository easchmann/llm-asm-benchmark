#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <stdarg.h>
#include <limits.h>
#include <float.h>
#include <errno.h>
#include <ctype.h>
#include <assert.h>
#include <time.h>
#include <complex.h>
#include <fenv.h>
#include <inttypes.h>
#include <iso646.h>
#include <locale.h>
#include <setjmp.h>
#include <signal.h>
#include <stdalign.h>
#include <stdatomic.h>
#include <stdbit.h>
#include <stdckdint.h>
#include <stdnoreturn.h>
#include <tgmath.h>
#include <threads.h>
#include <uchar.h>
#include <wchar.h>
#include <wctype.h>


void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    double *restrict x1_r = x1;
    double *restrict x2_r = x2;
    const double *restrict y1_r = y_1;
    const double *restrict y2_r = y_2;
    const double *restrict A_r = A;

    for (long i = 0; i < n; ++i) {
        const double *row = A_r + i * n;
        double dot = 0.0;
        const double y2_i = y2_r[i];

        for (long j = 0; j < n; ++j) {
            const double a = row[j];
            dot += a * y1_r[j];
            x2_r[j] += a * y2_i;
        }

        x1_r[i] += dot;
    }
}
