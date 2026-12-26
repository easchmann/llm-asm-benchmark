#include <sys/asm.h>
#include <sys/reg.h>
#include <x86intrin.h>

/*
 * void scal(long n, double a, double *x)
 *
 * System V AMD64 ABI:
 *   n   -> RDI
 *   a   -> XMM0
 *   x   -> RSI
 */
.text
.p2align 4
.globl scal
.type  scal,@function

scal:
    /* RDI = n (length)
     * RSI = x (pointer to array)
     * XMM0 = a (scalar)                                   */

    testq   %rdi, %rdi            # n <= 0 ?
    jle     .Ldone                # should not happen (n>=1), but be safe

    /* Broadcast scalar to all lanes of YMM registers */
    vbroadcastsd    %xmm0, %ymm0  # ymm0 = {a,a,a,a}

    /* ------------------------------------------------------------
     * Main vector loop: process 4 doubles (256-bit) per iteration
     * ----------------------------------------------------------*/
    movq    %rdi, %rcx            # rcx = n
    shrq    $2, %rcx              # rcx = n / 4
    je      .Lscalar_tail         # if n < 4 jump to tail

    /* Align pointer for aligned loads/stores if beneficial.
     * AVX allows unaligned 256-bit loads without fault, but aligned is faster. */
.Lvec_loop:
    vmovupd (%rsi), %ymm1         # load 4 doubles (unaligned ok)
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = a * x[i..i+3]
    vmovupd %ymm1, (%rsi)         # store back
    addq    $32, %rsi             # advance pointer by 4*8 = 32 bytes
    decq    %rcx
    jne     .Lvec_loop

    /* ------------------------------------------------------------
     * Tail: handle remaining 0-3 elements with scalar code
     * ----------------------------------------------------------*/
.Lscalar_tail:
    andq    $3, %rdi              # rdi = n % 4
    je      .Ldone

    /* Scalar cleanup using xmm registers (2 doubles per iter) */
    movsd   %xmm0, %xmm1          # xmm1 = a (low 64 bits)
    vmovsd  (%rsi), %xmm2         # load 1 double
    vmulsd  %xmm1, %xmm2, %xmm2   # multiply
    vmovsd  %xmm2, (%rsi)         # store
    decq    %rdi
    je      .Ldone
    addq    $8, %rsi

    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    decq    %rdi
    je      .Ldone
    addq    $8, %rsi

    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)

.Ldone:
    vzeroupper                    # clean upper YMM state for ABI
    ret

.size scal, .-scal
