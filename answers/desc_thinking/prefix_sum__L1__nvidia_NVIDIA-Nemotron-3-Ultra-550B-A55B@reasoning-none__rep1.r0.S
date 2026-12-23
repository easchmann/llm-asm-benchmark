#include <stddef.h>
#include <stdint.h>

/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64 calling convention:
 *   n  -> %rdi
 *   a  -> %rsi
 *   out -> %rdx
 *
 * Computes the inclusive prefix sum:
 *   s = 0
 *   for i = 0 .. n-1:
 *       s += a[i]
 *       out[i] = s
 */
.section .text
.balign 16
.globl prefix_sum
.type prefix_sum,@function
prefix_sum:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers we will use (%rbx, %r12)
     * ------------------------------------------------------------ */
    pushq   %rbx
    pushq   %r12

    movq    %rdi, %rcx        /* rcx = n (loop counter)            */
    movq    %rsi, %r8         /* r8  = a   (input pointer)         */
    movq    %rdx, %r9         /* r9  = out (output pointer)        */

    xorpd   %xmm0, %xmm0      /* xmm0 = running sum (lower 64-bit) */
    xorpd   %xmm1, %xmm1      /* xmm1 = running sum (upper 64-bit) */

    /* ------------------------------------------------------------
     * Vectorised loop: process 4 elements per iteration (256-bit)
     * ------------------------------------------------------------ */
    testq   %rcx, %rcx
    jle     .Lscalar_epilogue
    cmpq    $4, %rcx
    jl      .Lscalar_loop

.Lvec_loop:
    /* Load 4 int64 values from a */
    vmovdqu (%r8), %ymm2

    /* Prefix sum inside the vector:
     *   ymm2 = [a0, a1, a2, a3]
     *   want [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] + previous sums
     */
    vpslldq $8, %ymm2, %ymm3       /* shift left by 8 bytes (1 element) */
    vpaddq  %ymm2, %ymm3, %ymm2    /* add adjacent pairs                */
    vpslldq $16, %ymm2, %ymm3      /* shift by 2 elements               */
    vpaddq  %ymm2, %ymm3, %ymm2    /* accumulate                        */

    /* Add running sum from previous iterations */
    vpaddq  %xmm0, %xmm2, %xmm2    /* add lower 128-bit running sum     */
    vpermq  $0xFF, %ymm2, %ymm3    /* broadcast last element (lane 3)   */
    vextracti128 $1, %ymm2, %xmm1  /* upper 128 bits become next sum    */
    vinserti128 $1, %xmm1, %ymm3, %ymm3 /* combine for next iter       */
    vmovdqa %ymm3, %xmm0           /* keep low 128 as running sum       */

    /* Store results */
    vmovdqu %ymm2, (%r9)

    addq    $4, %r8
    addq    $4, %r9
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lvec_loop

    /* ------------------------------------------------------------
     * Scalar epilogue for remaining 0-3 elements
     * ------------------------------------------------------------ */
.Lscalar_loop:
    testq   %rcx, %rcx
    je      .Ldone
    movq    (%r8), %rbx
    addq    %rbx, %rax          /* rax holds scalar running sum */
    movq    %rax, (%r9)
    addq    $1, %r8
    addq    $1, %r9
    decq    %rcx
    jne     .Lscalar_loop

.Lscalar_epilogue:
    /* If we never entered vector loop, rax is still zero */
    testq   %rcx, %rcx
    je      .Ldone

.Ldone:
    /* ------------------------------------------------------------
     * Epilogue
     * ------------------------------------------------------------ */
    popq    %r12
    popq    %rbx
    ret

.size prefix_sum, .-prefix_sum
