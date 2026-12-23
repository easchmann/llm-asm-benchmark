/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1 += A   * y_1        (A is n x n, row-major: A[i*n + j])
 *   x2 += A^T * y_2
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Call-preserved registers rbx, r12-r15 are used for the outer loop state.
 *
 * IMPORTANT: VEX-encoded scalar ops (vaddsd/vmulsd/vmovsd with 128-bit
 * operands) zero bits 255:128 of their destination.  Therefore the four
 * vector partial sums (%ymm0..%ymm3) must never be written by a scalar
 * instruction before the horizontal reduction is finished.  The scalar
 * tail accumulates into %xmm8 instead, which is merged in at the end.
 */

        .file   "mvt.S"
        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* n                  */
        movq    %rdx, %r12              /* &x2[0]             */
        movq    %rcx, %r13              /* &y_1[0]            */
        movq    %r9,  %r14              /* A row pointer      */
        movq    %r8,  %r15              /* &y_2[i]            */
        leaq    (,%rbx,8), %r11         /* 8*n = row stride   */

        /* %rdi still holds n and is the row counter (no calls are made) */

        .p2align 4
.Lrow:
        /* ------------- reset the accumulators for row i ------------- */
        vxorpd  %ymm0, %ymm0, %ymm0     /* vector partial sums        */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8     /* scalar tail accumulator    */
        vbroadcastsd (%r15), %ymm4      /* ymm4 = y_2[i] (all lanes)  */

        movq    %r14, %rax              /* running A   pointer        */
        movq    %r13, %rcx              /* running y_1 pointer        */
        movq    %r12, %rdx              /* running x2  pointer        */
        movq    %rbx, %r10              /* columns left               */

        cmpq    $16, %r10
        jb      .Llt16

        .p2align 4
.Lloop16:
        /* ---- block 0 : columns 0..3 -> %ymm0 ---- */
        vmovupd (%rax), %ymm5           /* a                */
        vmovupd (%rcx), %ymm6           /* y_1[j..]         */
        vmulpd  %ymm6, %ymm5, %ymm6     /* a*y_1            */
        vaddpd  %ymm6, %ymm0, %ymm0
        vmovupd (%rdx), %ymm7           /* x2[j..]          */
        vmulpd  %ymm4, %ymm5, %ymm5     /* a*y_2[i]         */
        vaddpd  %ymm5, %ymm7, %ymm7
        vmovupd %ymm7, (%rdx)

        /* ---- block 1 : columns 4..7 -> %ymm1 ---- */
        vmovupd 32(%rax), %ymm5
        vmovupd 32(%rcx), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmovupd 32(%rdx), %ymm7
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm7, %ymm7
        vmovupd %ymm7, 32(%rdx)

        /* ---- block 2 : columns 8..11 -> %ymm2 ---- */
        vmovupd 64(%rax), %ymm5
        vmovupd 64(%rcx), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmovupd 64(%rdx), %ymm7
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm7, %ymm7
        vmovupd %ymm7, 64(%rdx)

        /* ---- block 3 : columns 12..15 -> %ymm3 ---- */
        vmovupd 96(%rax), %ymm5
        vmovupd 96(%rcx), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        vmovupd 96(%rdx), %ymm7
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm7, %ymm7
        vmovupd %ymm7, 96(%rdx)

        addq    $128, %rax
        addq    $128, %rcx
        addq    $128, %rdx
        subq    $16, %r10
        cmpq    $16, %r10
        jae     .Lloop16

.Llt16:
        cmpq    $4, %r10
        jb      .Ltail

        .p2align 4
.Lloop4:                                /* remaining groups of 4 cols  */
        vmovupd (%rax), %ymm5
        vmovupd (%rcx), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmovupd (%rdx), %ymm7
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm7, %ymm7
        vmovupd %ymm7, (%rdx)

        addq    $32, %rax
        addq    $32, %rcx
        addq    $32, %rdx
        subq    $4, %r10
        cmpq    $4, %r10
        jae     .Lloop4

.Ltail:
        testq   %r10, %r10
        jz      .Lrowend

        .p2align 4
.Lloop1:                                /* last 1..3 columns          */
        vmovsd  (%rax), %xmm5           /* a          */
        vmovsd  (%rcx), %xmm6           /* y_1[j]     */
        vmovsd  (%rdx), %xmm7           /* x2[j]      */
        vmulsd  %xmm6, %xmm5, %xmm6     /* a*y_1[j]   */
        vaddsd  %xmm6, %xmm8, %xmm8     /* -> scalar accumulator (NOT ymm0) */
        vmulsd  %xmm4, %xmm5, %xmm5     /* a*y_2[i]   */
        vaddsd  %xmm5, %xmm7, %xmm7     /* x2[j] + .. */
        vmovsd  %xmm7, (%rdx)
        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %rdx
        decq    %r10
        jnz     .Lloop1

.Lrowend:
        /* ---- merge the four vector partial sums ---- */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0     /* all partials summed lane-wise */

        /* ---- horizontal reduction (from here on scalar ops on %xmm0 are fine) ---- */
        vextractf128 $1, %ymm0, %xmm9   /* xmm9 = (s2, s3)              */
        vaddpd  %xmm9, %xmm0, %xmm0     /* xmm0 = (s0+s2, s1+s3)        */
        vhaddpd %xmm0, %xmm0, %xmm0     /* lane 0 = s0+s1+s2+s3         */
        vaddsd  %xmm8, %xmm0, %xmm0     /* + scalar tail contributions  */
        vaddsd  (%rsi), %xmm0, %xmm0    /* + current x1[i]              */
        vmovsd  %xmm0, (%rsi)

        addq    %r11, %r14              /* next row of A   */
        addq    $8, %rsi                /* &x1[i+1]        */
        addq    $8, %r15                /* &y_2[i+1]       */
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
