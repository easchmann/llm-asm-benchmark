/*
 *  scal(long n, double a, double *x)
 *
 *  x[i] = a * x[i]  for i = 0 .. n-1   (in place)
 *
 *  System V AMD64 ABI:
 *      %rdi = n , %xmm0 = a , %rsi = x
 *
 *  Uses AVX2 (256-bit) for the bulk, SSE2 scalar for the tail.
 *  Only caller-saved registers are used, so no stack frame is needed.
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        /* ymm1 = [a, a, a, a]   (xmm0 is left untouched, it still holds a) */
        vbroadcastsd    %xmm0, %ymm1

        /* split n into 4-wide chunks and a 0..3 element remainder */
        movq    %rdi, %r8
        shrq    $2, %r8                 /* r8 = n / 4          */
        movq    %rdi, %r9
        andq    $3, %r9                 /* r9 = n % 4          */

        testq   %r8, %r8
        je      .Ltail

        .p2align 4
.Lloop4:
        vmulpd  (%rsi), %ymm1, %ymm2    /* 4 doubles at a time  */
        vmovupd %ymm2, (%rsi)           /* unaligned store ok   */
        addq    $32, %rsi
        decq    %r8
        jne     .Lloop4

.Ltail:
        /* 2 remaining elements?  (xmm1 low half is [a, a]) */
        cmpq    $2, %r9
        jb      .Ltail1
        vmulpd  (%rsi), %xmm1, %xmm2
        vmovupd %xmm2, (%rsi)
        addq    $16, %rsi
        subq    $2, %r9

.Ltail1:
        /* 1 remaining element? */
        testq   %r9, %r9
        je      .Ldone
        vmulsd  (%rsi), %xmm0, %xmm2
        vmovsd  %xmm2, (%rsi)

.Ldone:
        vzeroupper                      /* avoid AVX/SSE transition penalty */
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
