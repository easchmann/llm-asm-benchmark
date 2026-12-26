/*
 *  void bicg(long m, long n, const double *A,
 *            double *s, double *q, const double *p, const double *r);
 *
 *  A is n x m, row-major:  A(i,j) = A[i*m + j]
 *      s = A^T * r     (m elements)     -- zeroed here, then accumulated
 *      q = A   * p     (n elements)
 *
 *  Register assignment:
 *      %r12 = m, %r13 = n (row bound), %r14 = &A[i][0], %r15 = s
 *      %r8  = &q[i], %r9 = p, %r10 = &r[i], %r11 = row index i
 *      %rcx = 8*m (row stride in bytes), %rbx = byte offset inside row
 *      %ymm7 = r[i] broadcast, %ymm1/%ymm2 = dot accumulators,
 *      %xmm14 = scalar tail accumulator
 *
 *  Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = m                     */
        movq    %rsi, %r13              /* r13 = n                     */
        movq    %rdx, %r14              /* r14 = &A[i][0]              */
        movq    %rcx, %r15              /* r15 = s                     */
        movq    48(%rsp), %r10          /* r10 = &r[i]  (7th argument) */
        movq    %r12, %rcx
        shlq    $3, %rcx                /* rcx = 8*m  (row stride)     */

        /* ---------------- s = 0 --------------------------------- */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %r15, %rbx
        movq    %r12, %rax
.Lzero:
        cmpq    $4, %rax
        jb      .Lzero_tail
        vmovupd %ymm0, (%rbx)
        addq    $32, %rbx
        subq    $4, %rax
        jmp     .Lzero
.Lzero_tail:
        cmpq    $2, %rax
        jb      .Lzero_one
        movq    $0, (%rbx)
        movq    $0, 8(%rbx)
        addq    $16, %rbx
        subq    $2, %rax
.Lzero_one:
        testq   %rax, %rax
        jz      .Lzero_done
        movq    $0, (%rbx)
.Lzero_done:

        /* ---------------- main loop over rows i ------------------ */
        xorq    %r11, %r11              /* i = 0                       */
.Lrow:
        vbroadcastsd (%r10), %ymm7      /* ymm7 = r[i] in every lane   */
        vxorpd  %ymm1, %ymm1, %ymm1     /* q accumulators              */
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %xmm14, %xmm14, %xmm14  /* scalar tail accumulator     */
        xorq    %rbx, %rbx              /* element offset inside row   */
        movq    %r12, %rax              /* remaining elements of row   */

        .p2align 4
.Linner:                                /* 8 elements per iteration    */
        cmpq    $8, %rax
        jb      .Ltail4
        vmovupd (%r14,%rbx), %ymm0
        vmovupd 32(%r14,%rbx), %ymm3
        vmulpd  (%r9,%rbx), %ymm0, %ymm4        /* A * p              */
        vmulpd  32(%r9,%rbx), %ymm3, %ymm5
        vaddpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  %ymm7, %ymm0, %ymm4             /* A * r[i]           */
        vmulpd  %ymm7, %ymm3, %ymm5
        vaddpd  (%r15,%rbx), %ymm4, %ymm4        /* s += A * r[i]      */
        vaddpd  32(%r15,%rbx), %ymm5, %ymm5
        vmovupd %ymm4, (%r15,%rbx)
        vmovupd %ymm5, 32(%r15,%rbx)
        addq    $64, %rbx
        subq    $8, %rax
        jmp     .Linner

.Ltail4:                                /* 4 elements                  */
        cmpq    $4, %rax
        jb      .Ltail2
        vmovupd (%r14,%rbx), %ymm0
        vmulpd  (%r9,%rbx), %ymm0, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmulpd  %ymm7, %ymm0, %ymm4
        vaddpd  (%r15,%rbx), %ymm4, %ymm4
        vmovupd %ymm4, (%r15,%rbx)
        addq    $32, %rbx
        subq    $4, %rax

.Ltail2:                                /* 2 elements (scalar acc)     */
        cmpq    $2, %rax
        jb      .Ltail1
        vmovsd  (%r14,%rbx), %xmm0
        vmulsd  (%r9,%rbx), %xmm0, %xmm4
        vaddsd  %xmm4, %xmm14, %xmm14
        vmulsd  %xmm7, %xmm0, %xmm4
        vaddsd  (%r15,%rbx), %xmm4, %xmm4
        vmovsd  %xmm4, (%r15,%rbx)
        vmovsd  8(%r14,%rbx), %xmm0
        vmulsd  8(%r9,%rbx), %xmm0, %xmm4
        vaddsd  %xmm4, %xmm14, %xmm14
        vmulsd  %xmm7, %xmm0, %xmm4
        vaddsd  8(%r15,%rbx), %xmm4, %xmm4
        vmovsd  %xmm4, 8(%r15,%rbx)
        addq    $16, %rbx
        subq    $2, %rax

.Ltail1:                                /* 1 element                   */
        testq   %rax, %rax
        jz      .Lrow_done
        vmovsd  (%r14,%rbx), %xmm0
        vmulsd  (%r9,%rbx), %xmm0, %xmm4
        vaddsd  %xmm4, %xmm14, %xmm14
        vmulsd  %xmm7, %xmm0, %xmm4
        vaddsd  (%r15,%rbx), %xmm4, %xmm4
        vmovsd  %xmm4, (%r15,%rbx)

.Lrow_done:                             /* horizontal sum -> q[i]      */
        vaddpd  %ymm2, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm1, %xmm2, %xmm3
        vshufpd $1, %xmm3, %xmm3, %xmm2
        vaddsd  %xmm3, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm14, %xmm3
        vmovsd  %xmm3, (%r8)

        addq    $8, %r8                 /* &q[i+1]                     */
        addq    $8, %r10                /* &r[i+1]                     */
        addq    %rcx, %r14              /* next row of A               */
        addq    $1, %r11
        cmpq    %r13, %r11
        jb      .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
