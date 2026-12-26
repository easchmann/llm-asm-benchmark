/*
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *  One "half-step" writes every interior element of the destination as
 *
 *      dst = src + 0.125*((src[i+1]-2*src[i]+src[i-1])     (i axis)
 *                       + (src[j+1]-2*src[j]+src[j-1])     (j axis)
 *                       + (src[k+1]-2*src[k]+src[k-1]));   (k axis)
 *
 *  Every timestep performs one A->B and one B->A half-step, hence the
 *  total number of sweeps is 2*tsteps and the roles of A and B simply
 *  alternate.  Boundary elements are only read, never written.
 *
 *  Register allocation (no calls are made, so every register is usable):
 *      r13 = 8*n*n  (byte stride of one plane)
 *      r14 = 8*n    (byte stride of one row)
 *      r15 = number of sweeps left
 *      rdi, rbx = running src/dst row pointers (element k=0)
 *      rax = plane counter, rcx = row counter
 *      r8  = &src[i][j][1], r9 = &dst[i][j][1]
 *      r10 = &src[i][j-1][1], r11 = &src[i][j+1][1]
 *      r12 = &src[i-1][j][1], rbp = &src[i+1][j][1]
 *      rdx = byte offset of the current element inside the row
 *      rsi = end offset of the running k-loop
 *      ymm15 = 0.125 broadcast over 4 lanes (xmm15 holds it as well)
 */

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp               /* stack is 16-byte aligned */
        movq    %rdx, (%rsp)            /* src array base          */
        movq    %rcx, 8(%rsp)           /* dst array base          */

        leaq    (,%rsi,8), %r14         /* r14 = 8*n   (row stride)  */
        movq    %r14, %r13
        imulq   %rsi, %r13              /* r13 = 8*n*n (plane stride)*/

        leaq    (%rdi,%rdi), %r15       /* 2*tsteps sweeps           */

        vbroadcastsd .LC0(%rip), %ymm15 /* 0.125 in every lane       */

        testq   %r15, %r15
        jle     .Ldone

        .p2align 4
.Lsweep:
        movq    (%rsp), %rdi            /* src base */
        movq    8(%rsp), %rbx           /* dst base */
        addq    %r13, %rdi
        addq    %r14, %rdi              /* src[1][1][0] */
        addq    %r13, %rbx
        addq    %r14, %rbx              /* dst[1][1][0] */

        movq    %r14, %rax
        shrq    $3, %rax
        subq    $2, %rax                /* i counter = n-2 */

        .p2align 4
.Lplane:
        movq    %r14, %rcx
        shrq    $3, %rcx
        subq    $2, %rcx                /* j counter = n-2 */

        .p2align 4
.Lrow:
        leaq    8(%rdi), %r8            /* &src[i][j][1]   */
        leaq    8(%rbx), %r9            /* &dst[i][j][1]   */
        movq    %r8, %r10
        subq    %r14, %r10              /* &src[i][j-1][1] */
        movq    %r8, %r11
        addq    %r14, %r11              /* &src[i][j+1][1] */
        movq    %r8, %r12
        subq    %r13, %r12              /* &src[i-1][j][1] */
        movq    %r8, %rbp
        addq    %r13, %rbp              /* &src[i+1][j][1] */

        /* ---- vectorised part: 4 points (k..k+3) per iteration ----------
           last usable offset: 8n-48  (the chunk then covers k=n-5..n-2) */
        xorl    %edx, %edx
        leaq    -48(%r14), %rsi
        cmpq    %rsi, %rdx
        jg      .Lscalar

        .p2align 4
.Lvec:
        vmovupd (%r8,%rdx,1), %ymm0             /* center */
        vmovupd -8(%r8,%rdx,1), %ymm1           /* k-1    */
        vmovupd 8(%r8,%rdx,1), %ymm2            /* k+1    */
        vmovupd (%r10,%rdx,1), %ymm3            /* j-1    */
        vmovupd (%r11,%rdx,1), %ymm4            /* j+1    */
        vmovupd (%r12,%rdx,1), %ymm5            /* i-1    */
        vmovupd (%rbp,%rdx,1), %ymm6            /* i+1    */

        vaddpd  %ymm0, %ymm0, %ymm7             /* 2*c    */
        vsubpd  %ymm7, %ymm2, %ymm2             /* (k+1) - 2c */
        vaddpd  %ymm1, %ymm2, %ymm2             /* + (k-1)    */
        vsubpd  %ymm7, %ymm4, %ymm4             /* (j+1) - 2c */
        vaddpd  %ymm3, %ymm4, %ymm4             /* + (j-1)    */
        vsubpd  %ymm7, %ymm6, %ymm6             /* (i+1) - 2c */
        vaddpd  %ymm5, %ymm6, %ymm6             /* + (i-1)    */

        vmulpd  %ymm15, %ymm6, %ymm6            /* 0.125*d_i  */
        vaddpd  %ymm6, %ymm0, %ymm0             /* c + ...    */
        vmulpd  %ymm15, %ymm4, %ymm4            /* 0.125*d_j  */
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm2, %ymm2            /* 0.125*d_k  */
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd %ymm0, (%r9,%rdx,1)

        addq    $32, %rdx
        cmpq    %rsi, %rdx
        jle     .Lvec

        /* ---- scalar tail: remaining 0..3 points of the row ---- */
.Lscalar:
        leaq    -24(%r14), %rsi                 /* offset of k = n-2 */
        cmpq    %rsi, %rdx
        jg      .Lrowend

        .p2align 4
.Lscal:
        vmovsd  (%r8,%rdx,1), %xmm0
        vmovsd  -8(%r8,%rdx,1), %xmm1
        vmovsd  8(%r8,%rdx,1), %xmm2
        vmovsd  (%r10,%rdx,1), %xmm3
        vmovsd  (%r11,%rdx,1), %xmm4
        vmovsd  (%r12,%rdx,1), %xmm5
        vmovsd  (%rbp,%rdx,1), %xmm6

        vaddsd  %xmm0, %xmm0, %xmm7
        vsubsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vsubsd  %xmm7, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6

        vmulsd  %xmm15, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        vmovsd  %xmm0, (%r9,%rdx,1)

        addq    $8, %rdx
        cmpq    %rsi, %rdx
        jle     .Lscal

.Lrowend:
        addq    %r14, %rdi
        addq    %r14, %rbx
        decq    %rcx
        jg      .Lrow

        /* The row loop advanced (n-2) rows; the next plane's row j=1 is
           at delta = plane_stride - (n-2)*row_stride = 2*row_stride.     */
        leaq    (%rdi,%r14,2), %rdi
        leaq    (%rbx,%r14,2), %rbx
        decq    %rax
        jg      .Lplane

        /* next half-step: swap source and destination */
        movq    (%rsp), %rax
        movq    8(%rsp), %rcx
        movq    %rcx, (%rsp)
        movq    %rax, 8(%rsp)

        decq    %r15
        jg      .Lsweep

.Ldone:
        vzeroupper
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size heat3d, .-heat3d

        .section .rodata
        .align 8
.LC0:
        .double 0.125
