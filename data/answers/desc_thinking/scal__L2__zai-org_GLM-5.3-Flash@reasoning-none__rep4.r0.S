/*
 * scal: x[i] = a * x[i], i = 0 .. n-1
 *
 * void scal(long n, double a, double *x)
 *
 * System V AMD64 calling convention:
 *   n -> rdi        a -> xmm0 (low double)        x -> rsi
 *
 * Main loop uses AVX (256-bit, 4 doubles per iteration).
 * The remainder (n & 3) is handled one element at a time.
 * Only caller-saved registers are used.
 */

        .text
        .globl  scal
        .type   scal, @function

scal:
        /* ymm0 = { a, a, a, a }   (low lane of xmm0 is still 'a') */
        vbroadcastsd    %xmm0, %ymm0

        /* r8d = n & 3  (remainder count; only low bits of n matter) */
        movl    %edi, %r8d
        andl    $3, %r8d

        /* rax = n >> 2  (number of full 4-double vectors) */
        movq    %rdi, %rax
        shrq    $2, %rax

        /* ---- vector loop: 4 doubles per iteration ---- */
        testq   %rax, %rax
        je      .Ltail
        .p2align 4
.Lvec:
        vmulpd  (%rsi), %ymm0, %ymm1    /* ymm1 = a * x[i..i+3] */
        vmovupd %ymm1, (%rsi)           /* store back (unaligned OK) */
        addq    $32, %rsi
        subq    $1, %rax
        jne     .Lvec

.Ltail:
        /* ---- scalar tail: up to 3 remaining doubles ---- */
        testl   %r8d, %r8d
        je      .Ldone
.Lscalar:
        vmulsd  (%rsi), %xmm0, %xmm1    /* xmm1[63:0] = a * x[i] */
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        subl    $1, %r8d
        jne     .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal
