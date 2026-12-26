/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:
 *   n  -> %rdi     (long)
 *   a  -> %xmm0    (double, 2nd arg is FP => FP register)
 *   x  -> %rsi     (double *)
 *
 * Multiplies x[0..n-1] by a in place.
 */

        .text
        .globl  scal
        .type   scal, @function
scal:
        /* Broadcast a into all four double lanes of %ymm0.
           The low lane of %xmm0 still holds a for scalar tail code. */
        vbroadcastsd %xmm0, %ymm0

        movq    %rdi, %rdx              /* %rdx = number of elements left */
        cmpq    $4, %rdx
        jb      .Ltail2

        .p2align 5
.Lloop4:                                /* 4 doubles (32 bytes) per iteration */
        vmovupd (%rsi), %ymm1           /* unaligned load is always safe      */
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .Lloop4

.Ltail2:                                /* handle a remaining pair, if any */
        cmpq    $2, %rdx
        jb      .Ltail1
        vmovupd (%rsi), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1
        vmovupd %xmm1, (%rsi)
        addq    $16, %rsi
        subq    $2, %rdx

.Ltail1:                                /* remaining single element */
        testq   %rdx, %rdx
        jz      .Ldone
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)

.Ldone:
        vzeroupper                      /* avoid AVX->SSE transition penalty */
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
