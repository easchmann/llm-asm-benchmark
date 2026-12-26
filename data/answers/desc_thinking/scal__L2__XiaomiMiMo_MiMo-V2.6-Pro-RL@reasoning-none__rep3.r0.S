/*
 * scal(long n, double a, double *x)
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 *
 * Computes x[i] *= a for i in [0, n).
 *
 * The routine uses a safe unaligned peeling to a 32-byte boundary,
 * processes 8 elements (2 AVX vectors) per iteration in the main loop,
 * and finishes with scalar SSE2 multiplies in the tail.
 */

        .text
        .p2align 4
        .globl scal
        .type scal, @function
scal:
        testq   %rdi, %rdi
        jle     .Lreturn

        /* Broadcast 'a' to all four lanes of a ymm register. */
        vmovddup %xmm0, %ymm0

        /* ---- Prologue: peel scalar elements until x is 32B aligned ---- */
        testb   $24, %sil               /* if ((uintptr_t)x & 0x18) == 0, aligned */
        je      .Lmain

.Lprologue:
        vmulsd  (%rsi), %xmm0, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        subq    $1, %rdi
        jz      .Lreturn
        testb   $24, %sil
        jne     .Lprologue

        /* ---- Main loop: process 8 doubles (2 ymm vectors) per iter ---- */
.Lmain:
        cmpq    $8, %rdi
        jb      .Ltail

        movq    %rdi, %rcx
        shrq    $3, %rcx                /* rcx = n / 8 (>= 1) */
        andq    $7, %rdi                /* rdi = n % 8 (tail count) */

        /* For correctness with rcx == 1, rely on the duplicated store
           being overwritten by the same value (x is 32B aligned). */

        .p2align 4
.Lloop:
        vmulpd  (%rsi), %ymm0, %ymm1
        vmulpd  32(%rsi), %ymm0, %ymm2
        vmovapd %ymm1, (%rsi)
        vmovapd %ymm2, 32(%rsi)
        addq    $64, %rsi
        subq    $1, %rcx
        jnz     .Lloop

        /* ---- Tail: handle remaining elements with scalar SSE2 ---- */
.Ltail:
        testq   %rdi, %rdi
        jz      .Lreturn

.Ltailloop:
        vmulsd  (%rsi), %xmm0, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        subq    $1, %rdi
        jnz     .Ltailloop

.Lreturn:
        vzeroupper
        ret

        .size scal, .-scal

        .section .note.GNU-stack, "", @progbits
