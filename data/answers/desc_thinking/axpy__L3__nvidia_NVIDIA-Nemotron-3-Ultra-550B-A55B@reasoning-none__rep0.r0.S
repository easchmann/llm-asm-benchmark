/*
 * AXPY implementation for x86-64 using AVX2/AVX/SSE2.
 * Computes y[i] += a * x[i] for i = 0..n-1.
 * System V AMD64 ABI: n in %rdi, a in %xmm0, x in %rsi, y in %rdx.
 */
#include <immintrin.h>

.section .text
.balign 16
.globl axpy
.type  axpy,@function
axpy:
    /* Arguments:
     *   %rdi = n (long)
     *   %xmm0 = a (double)
     *   %rsi = x (const double *)
     *   %rdx = y (double *)
     */

    testq   %rdi, %rdi
    jle     .Ldone

    /* Broadcast scalar 'a' into vector registers */
    vbroadcastsd %xmm0, %ymm0          # YMM0 = [a,a,a,a]

    /* Align pointers for vector loads */
    movq    %rsi, %r8                  # r8 = x
    movq    %rdx, %r9                  # r9 = y
    movq    %rdi, %rcx                 # rcx = n

    /* Process misaligned prologue (scalar) until y is 32-byte aligned */
    testq   $31, %r9
    jz      .Laligned_loop

.Lprologue:
    testq   %rcx, %rcx
    jz      .Ldone
    vmovsd  (%r8), %xmm1               # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1        # a * x[i]
    vaddsd  (%r9), %xmm1, %xmm1        # + y[i]
    vmovsd  %xmm1, (%r9)               # store y[i]
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    testq   $31, %r9
    jnz     .Lprologue

    /* Main vector loop: 4 doubles per iteration (256-bit) */
.Laligned_loop:
    cmpq    $4, %rcx
    jl      .Lepilogue

    /* Load 4 doubles from x */
    vmovupd (%r8), %ymm1
    /* Multiply by a */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* Load y, add, store */
    vaddpd  (%r9), %ymm1, %ymm1
    vmovupd %ymm1, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rcx
    jmp     .Laligned_loop

    /* Epilogue: handle remaining 1-3 elements */
.Lepilogue:
    testq   %rcx, %rcx
    jz      .Ldone

    cmpq    $2, %rcx
    jl      .Lscalar1
    /* 2 elements */
    vmovupd (%r8), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vaddpd  (%r9), %xmm1, %xmm1
    vmovupd %xmm1, (%r9)
    addq    $16, %r8
    addq    $16, %r9
    subq    $2, %rcx

.Lscalar1:
    testq   %rcx, %rcx
    jz      .Ldone
    /* 1 element */
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r9), %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
