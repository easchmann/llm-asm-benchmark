#include <sys/asm.h>

/*
 * void scal(long n, double a, double *x)
 *
 * Multiplies each element of vector x by scalar a.
 * x has n elements, updated in place.
 * n >= 1.
 *
 * System V AMD64 calling convention:
 *   n  -> RDI
 *   a  -> XMM0
 *   x  -> RSI
 */
.section .text
.balign 16
.globl scal
.type scal, @function

scal:
    /* ------------------------------------------------------------
     * Setup
     * ----------------------------------------------------------*/
    movq    %rdi, %rcx          # rcx = n
    shrq    $2, %rcx            # rcx = n / 4  (vector iteration count)

    movq    %rdi, %rdx          # rdx = n
    andq    $3, %rdx            # rdx = n % 4  (remainder count)

    vbroadcastsd %xmm0, %ymm0   # ymm0 = {a, a, a, a}

    /* ------------------------------------------------------------
     * Vector loop: process 4 doubles per iteration (AVX2)
     * ----------------------------------------------------------*/
    testq   %rcx, %rcx
    jz      .Lremainder_loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1       # load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1 # multiply by broadcasted a
    vmovupd %ymm1, (%rsi)       # store 4 doubles (unaligned)

    addq    $32, %rsi           # advance pointer by 4*8 = 32 bytes
    decq    %rcx
    jnz     .Lvector_loop

    /* ------------------------------------------------------------
     * Remainder loop: process 0-3 remaining elements (SSE2 scalar)
     * ----------------------------------------------------------*/
.Lremainder_loop:
    testq   %rdx, %rdx
    jz      .Ldone

    movsd   (%rsi), %xmm1       # load one double
    mulsd   %xmm0, %xmm1        # multiply by scalar a (low 64 bits of xmm0)
    movsd   %xmm1, (%rsi)       # store result

    addq    $8, %rsi            # advance pointer by 8 bytes
    decq    %rdx
    jnz     .Lremainder_loop

.Ldone:
    ret

.size scal, .-scal
