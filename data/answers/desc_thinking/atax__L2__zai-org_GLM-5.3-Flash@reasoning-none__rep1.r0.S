/* call-id: 231604 */
/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * Computes:  y = A^T (A x),   A is m x n row-major: A[i*n + j]
 *   phase 1:  tmp[i] = sum_j A[i*n+j] * x[j]        (tmp = A*x)
 *   phase 2:  y[j]   = sum_i A[i*n+j] * tmp[i]      (y = A^T * tmp)
 *             implemented as: y = 0; for each i: y += tmp[i] * row_i(A)
 *
 * GNU as (AT&T syntax), x86-64 System V ABI, Linux.
 * Uses AVX (VEX) instructions only - no FMA, no AVX2/AVX-512.
 * All vector loads/stores are unaligned-safe (movupd/movsd).
 */

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function
atax:
        endbr64
        pushq   %rbx                    /* callee-saved regs used below    */
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* register map:
           %rbx = n      %r12 = m     %r13 = A     %r14 = x    %r15 = y
           %r9  = tmp    %r8  = n8 = n & ~7 (full-yimm count)
           %r10 = current row pointer   %rcx = i     %rdx = j        */
        movq    %rdi, %r12
        movq    %rsi, %rbx
        movq    %rdx, %r13
        movq    %rcx, %r14
        movq    %r8,  %r15              /* tmp stays in %r9 */
        movq    %rbx, %r8
        andq    $-8, %r8

/* ---------------------- phase 1: tmp = A * x ------------------------- */
        movq    %r13, %r10              /* row pointer = &A[0][0] */
        xorl    %ecx, %ecx              /* i = 0 */
        testq   %r12, %r12
        je      .Lphase2
.Lp1_row:
        vxorpd  %xmm0, %xmm0, %xmm0     /* accumulator 0 (full ymm zeroed) */
        vxorpd  %xmm1, %xmm1, %xmm1     /* accumulator 1 */
        xorl    %edx, %edx              /* j = 0 */
        testq   %r8, %r8
        je      .Lp1_tail
        .p2align 4
.Lp1_vec:                               /* 8 doubles per iteration */
        vmovupd (%r10,%rdx,8), %ymm2    /* A[i][j .. j+3] */
        vmovupd (%r14,%rdx,8), %ymm3    /* x[j .. j+3]    */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r10,%rdx,8), %ymm4  /* A[i][j+4 .. j+7] */
        vmovupd 32(%r14,%rdx,8), %ymm5  /* x[j+4 .. j+7]    */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $8, %rdx
        cmpq    %r8, %rdx
        jb      .Lp1_vec
        vaddpd  %ymm1, %ymm0, %ymm0     /* merge the two accumulators */
.Lp1_tail:                              /* scalar tail: j in [n8, n) */
        cmpq    %rbx, %rdx
        jae     .Lp1_store
.Lp1_tail_loop:
        vmovsd  (%r10,%rdx,8), %xmm2
        vmulsd  (%r14,%rdx,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rdx
        cmpq    %rbx, %rdx
        jb      .Lp1_tail_loop
.Lp1_store:                             /* horizontal reduce -> tmp[i] */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%rcx,8)     /* tmp[i] = row dot product */
        leaq    (%r10,%rbx,8), %r10     /* advance to next matrix row */
        incq    %rcx
        cmpq    %r12, %rcx
        jb      .Lp1_row

/* ------------------- phase 2: y = A^T * tmp -------------------------- */
.Lphase2:
        vxorpd  %xmm3, %xmm3, %xmm3     /* ymm3 = 0.0 (y is output only) */
        xorl    %edx, %edx
        testq   %r8, %r8
        je      .Lzero_tail
        .p2align 4
.Lzero_vec:                             /* zero y, 8 doubles per iteration */
        vmovupd %ymm3, (%r15,%rdx,8)
        vmovupd %ymm3, 32(%r15,%rdx,8)
        addq    $8, %rdx
        cmpq    %r8, %rdx
        jb      .Lzero_vec
.Lzero_tail:
        cmpq    %rbx, %rdx
        jae     .Lp2_init
.Lzero_tail_loop:
        vmovsd  %xmm3, (%r15,%rdx,8)
        incq    %rdx
        cmpq    %rbx, %rdx
        jb      .Lzero_tail_loop

.Lp2_init:
        movq    %r13, %r10              /* row pointer back to &A[0][0] */
        xorl    %ecx, %ecx              /* i = 0 */
        testq   %r12, %r12
        je      .Ldone
.Lp2_row:
        vbroadcastsd (%r9,%rcx,8), %ymm3    /* all lanes = tmp[i] */
        xorl    %edx, %edx              /* j = 0 */
        testq   %r8, %r8
        je      .Lp2_tail
        .p2align 4
.Lp2_vec:                               /* y += tmp[i] * row_i(A), 8 dbl/iter */
        vmovupd (%r10,%rdx,8), %ymm2    /* A[i][j .. j+3] */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  (%r15,%rdx,8), %ymm2, %ymm2 /* += y[j .. j+3] */
        vmovupd %ymm2, (%r15,%rdx,8)        /* -> y[j .. j+3] */
        vmovupd 32(%r10,%rdx,8), %ymm2  /* A[i][j+4 .. j+7] */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  32(%r15,%rdx,8), %ymm2, %ymm2
        vmovupd %ymm2, 32(%r15,%rdx,8)
        addq    $8, %rdx
        cmpq    %r8, %rdx
        jb      .Lp2_vec
.Lp2_tail:                              /* scalar tail: j in [n8, n) */
        cmpq    %rbx, %rdx
        jae     .Lp2_next
.Lp2_tail_loop:
        vmovsd  (%r10,%rdx,8), %xmm2
        vmulsd  %xmm3, %xmm2, %xmm2     /* * tmp[i]  (low lane of %ymm3) */
        vaddsd  (%r15,%rdx,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r15,%rdx,8)
        incq    %rdx
        cmpq    %rbx, %rdx
        jb      .Lp2_tail_loop
.Lp2_next:
        leaq    (%r10,%rbx,8), %r10     /* advance to next matrix row */
        incq    %rcx
        cmpq    %r12, %rcx
        jb      .Lp2_row

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
