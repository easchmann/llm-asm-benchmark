        .text
        .file   "mvt.S"

        .globl  mvt
        .type   mvt, @function

/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * x1[i] += sum_j A[i*n + j] * y_1[j];
 * x2[j] += sum_i A[i*n + j] * y_2[i];     (i.e. x2 += A^T * y_2)
 *
 * System V AMD64:  rdi=n  rsi=x1  rdx=x2  rcx=y_1  r8=y_2  r9=A
 *
 * Outer loop runs over rows i of A.  For row i the inner loop walks the
 * contiguous block A[i*n .. i*n+n-1] once and does both updates:
 *   x1[i] += A[i*n+j] * y_1[j]        (accumulated in vector registers)
 *   x2[j] += A[i*n+j] * y_2[i]        (y_2[i] is broadcast once per row)
 * x2 has only n elements, so its base pointer NEVER advances: every row
 * updates the same block x2[0..n-1].
 */
        .p2align 4
mvt:
        pushq   %r12
        pushq   %r13
        pushq   %r15

        movq    %rdx, %r12              /* x2 base, constant for all rows  */
        movq    %r8,  %r13              /* y_2 cursor (one element / row)  */
        movq    %rdi, %r15              /* rows still to process           */
        movq    %r9,  %r11              /* cursor running through A        */

        .p2align 4
.Lrow:
        /* ---------- one row of A: n consecutive doubles ---------- */
        vxorpd  %ymm0, %ymm0, %ymm0     /* 4 vector accumulators for x1[i] */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm6, %xmm6, %xmm6     /* scalar leftover accumulator     */
        vbroadcastsd (%r13), %ymm7      /* b = y_2[i]                      */

        movq    %rcx, %rdx              /* %rdx = cursor over y_1          */
        movq    %r12, %rax              /* %rax = cursor over x2 (base)    */
        movq    %rdi, %r8               /* columns left in this row        */

        cmpq    $16, %r8
        jb      .Lrow4

        .p2align 4
.Lrow16:                                /* 16 doubles per iteration        */
        /* chunk 0 -> ymm0 */
        vmovupd         (%r11), %ymm4
        vmulpd          (%rdx), %ymm4, %ymm5
        vaddpd          %ymm5, %ymm0, %ymm0
        vmulpd          %ymm7, %ymm4, %ymm4
        vmovupd         (%rax), %ymm5
        vaddpd          %ymm4, %ymm5, %ymm5
        vmovupd         %ymm5, (%rax)
        /* chunk 1 -> ymm1 */
        vmovupd        32(%r11), %ymm4
        vmulpd         32(%rdx), %ymm4, %ymm5
        vaddpd          %ymm5, %ymm1, %ymm1
        vmulpd          %ymm7, %ymm4, %ymm4
        vmovupd        32(%rax), %ymm5
        vaddpd         %ymm4, %ymm5, %ymm5
        vmovupd         %ymm5, 32(%rax)
        /* chunk 2 -> ymm2 */
        vmovupd        64(%r11), %ymm4
        vmulpd         64(%rdx), %ymm4, %ymm5
        vaddpd          %ymm5, %ymm2, %ymm2
        vmulpd          %ymm7, %ymm4, %ymm4
        vmovupd        64(%rax), %ymm5
        vaddpd          %ymm4, %ymm5, %ymm5
        vmovupd         %ymm5, 64(%rax)
        /* chunk 3 -> ymm3 */
        vmovupd        96(%r11), %ymm4
        vmulpd         96(%rdx), %ymm4, %ymm5
        vaddpd          %ymm5, %ymm3, %ymm3
        vmulpd          %ymm7, %ymm4, %ymm4
        vmovupd        96(%rax), %ymm5
        vaddpd          %ymm4, %ymm5, %ymm5
        vmovupd         %ymm5, 96(%rax)

        addq    $128, %r11
        addq    $128, %rdx
        addq    $128, %rax
        subq    $16,  %r8
        cmpq    $16,  %r8
        jae     .Lrow16

.Lrow4:                                 /* 4 doubles per iteration         */
        cmpq    $4, %r8
        jb      .Lrow1
        vmovupd         (%r11), %ymm4
        vmulpd          (%rdx), %ymm4, %ymm5
        vaddpd          %ymm5, %ymm0, %ymm0
        vmulpd          %ymm7, %ymm4, %ymm4
        vmovupd         (%rax), %ymm5
        vaddpd          %ymm4, %ymm5, %ymm5
        vmovupd         %ymm5, (%rax)
        addq    $32, %r11
        addq    $32, %rdx
        addq    $32, %rax
        subq    $4,  %r8
        jmp     .Lrow4

        .p2align 4
.Lrow1:                                 /* fewer than 4 left: scalar       */
        testq   %r8, %r8
        jz      .Lrow_sum
        vmovsd          (%r11), %xmm4
        vmulsd          (%rdx), %xmm4, %xmm5
        vaddsd          %xmm5, %xmm6, %xmm6
        vmulsd          %xmm7, %xmm4, %xmm4
        vmovsd          (%rax), %xmm5
        vaddsd          %xmm4, %xmm5, %xmm5
        vmovsd          %xmm5, (%rax)
        addq    $8, %r11
        addq    $8, %rdx
        addq    $8, %rax
        decq    %r8
        jmp     .Lrow1

        .p2align 4
.Lrow_sum:                              /* horizontal sum -> x1[i]         */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1   /* upper 128 bits -> xmm1          */
        vaddpd  %xmm1, %xmm0, %xmm0     /* [s0+s2, s1+s3]                  */
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* full dot product                */
        vaddsd  %xmm6, %xmm0, %xmm0     /* plus the scalar leftovers       */
        vaddsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi

        addq    $8, %r13                /* y_2 next element                */
        decq    %r15
        jnz     .Lrow

        vzeroupper
        popq    %r15
        popq    %r13
        popq    %r12
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
