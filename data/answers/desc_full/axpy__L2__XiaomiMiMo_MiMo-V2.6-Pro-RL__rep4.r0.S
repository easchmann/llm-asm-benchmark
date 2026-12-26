/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * System V AMD64 calling convention:
 *   n   : %rdi   (long)
 *   a   : %xmm0  (double)
 *   x   : %rsi   (const double *)
 *   y   : %rdx   (double *)        -- input and output
 *
 * Computes y[i] = a*x[i] + y[i] for i = 0 .. n-1.
 *
 * No FMA instructions are used, so the result is bit-identical to the
 * straightforward scalar version: one rounding for the multiplication,
 * one rounding for the addition.
 */

        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        /* broadcast the scalar a over all four qwords of ymm8 */
        vbroadcastsd    %xmm0, %ymm8              /* ymm8 = [a a a a] */

        movq            %rdi, %rcx                /* rcx = remaining elements */
        cmpq            $8, %rcx
        jb              .Ltail

        /* ---- 8 doubles per iteration (two ymm chunks) ---- */
        .p2align 4
.Lloop8:
        vmovupd         (%rsi), %ymm0
        vmovupd         32(%rsi), %ymm1
        vmovupd         (%rdx), %ymm2
        vmovupd         32(%rdx), %ymm3
        vmulpd          %ymm8, %ymm0, %ymm0       /* a*x0 */
        vmulpd          %ymm8, %ymm1, %ymm1       /* a*x1 */
        vaddpd          %ymm2, %ymm0, %ymm0       /* a*x0 + y0 */
        vaddpd          %ymm3, %ymm1, %ymm1       /* a*x1 + y1 */
        vmovupd         %ymm0, (%rdx)
        vmovupd         %ymm1, 32(%rdx)
        addq            $64, %rsi
        addq            $64, %rdx
        subq            $8, %rcx
        cmpq            $8, %rcx
        jae             .Lloop8

        /* ---- remainder: 0..7 elements ---- */
.Ltail:
        testq           %rcx, %rcx
        jz              .Ldone

        cmpq            $4, %rcx
        jb              .Ltail_half

        /* 4 doubles */
        vmovupd         (%rsi), %ymm0
        vmovupd         (%rdx), %ymm1
        vmulpd          %ymm8, %ymm0, %ymm0
        vaddpd          %ymm1, %ymm0, %ymm0
        vmovupd         %ymm0, (%rdx)
        addq            $32, %rsi
        addq            $32, %rdx
        subq            $4, %rcx
        jz              .Ldone

        /* 2 doubles */
.Ltail_half:
        cmpq            $2, %rcx
        jb              .Ltail_one

        movupd          (%rsi), %xmm0
        movupd          (%rdx), %xmm1
        mulpd           %xmm8, %xmm0              /* low half of ymm8 = [a a] */
        addpd           %xmm1, %xmm0
        movupd          %xmm0, (%rdx)
        addq            $16, %rsi
        addq            $16, %rdx
        subq            $2, %rcx
        jz              .Ldone

        /* last element */
.Ltail_one:
        movsd           (%rsi), %xmm0
        mulsd           %xmm8, %xmm0
        addsd           (%rdx), %xmm0
        movsd           %xmm0, (%rdx)

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
