/*
 * scal: Multiply every element of vector x by scalar a (in place).
 *
 * Prototype: void scal(long n, double a, double *x);
 *
 * Calling convention (System V AMD64 ABI):
 *   n  -> %rdi (first integer argument)
 *   a  -> %xmm0 (first FP argument)
 *   x  -> %rsi (second integer argument)
 *
 * The function must be usable from C.  No other functions are called.
 * Uses AVX2 (256-bit YMM registers) for the main loop and SSE2 (128-bit
 * XMM registers) for the tail.  Works for any n >= 1.
 */
    .file   "scal.S"
    .text
    .globl  scal
    .type   scal, @function
    .align  16
scal:
    /* Broadcast scalar 'a' (in %xmm0) to all four lanes of %ymm0. */
    vbroadcastsd    %xmm0, %ymm0

    /* Quick check: if n < 4, skip the vector loop entirely. */
    cmpq    $3, %rdi
    jbe     .Ltail

    /* Align the destination pointer to a 32-byte boundary.
       We will process up to three elements with scalar SSE instructions
       before entering the aligned 256-bit loop. */
    movq    %rsi, %rax                /* copy pointer to %rax */
    andq    $31, %rax                 /* offset within 32-byte line */
    testq   %rax, %rax
    jz      .Laligned                 /* already aligned */

    /* Number of doubles needed to reach alignment: (32 - offset) / 8 */
    negq    %rax
    shrq    $3, %rax                  /* divide by 8 (size of double) */
    cmpq    %rdi, %rax
    cmovg   %rdi, %rax                /* clamp to n */
    testq   %rax, %rax
    jz      .Laligned

    /* Scalar prologue: handle 1-3 elements with 128-bit moves. */
    subq    %rax, %rdi                /* decrease remaining count */
.Lprologue_loop:
    vmovsd  (%rsi), %xmm1             /* load x[i] */
    vmulsd  %xmm0, %xmm1, %xmm1       /* multiply by a (low lane of %xmm0 holds a) */
    vmovsd  %xmm1, (%rsi)             /* store result */
    addq    $8, %rsi
    decq    %rax
    jnz     .Lprologue_loop

    /* At this point %rsi is 32-byte aligned. */
.Laligned:
    /* Main vector loop: process 4 doubles per iteration. */
    cmpq    $3, %rdi
    jbe     .Ltail                    /* fewer than 4 left */

.Lvector_loop:
    vmovupd (%rsi), %ymm1             /* unaligned load is fine on aligned addr */
    vmulpd  %ymm0, %ymm1, %ymm1       /* multiply 4 doubles */
    vmovupd %ymm1, (%rsi)             /* store */
    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $3, %rdi
    ja      .Lvector_loop

    /* Tail: 0-3 elements remaining. */
.Ltail:
    testq   %rdi, %rdi
    jz      .Ldone
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                        /* clean upper YMM state for SSE callers */
    ret
    .size   scal, .-scal
