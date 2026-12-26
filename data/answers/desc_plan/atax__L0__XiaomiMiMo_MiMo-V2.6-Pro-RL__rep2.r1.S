/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp);
 *
 * x86-64, System V AMD64 ABI, GNU assembler, AT&T syntax.
 * A is m x n, row-major.  Uses AVX/AVX2 256-bit packed double in the
 * main loops, VEX-128 and scalar (SSE2-shape) ops for tails.
 * No calls, no AVX-512.
 *
 * Register map after the prologue:
 *   %rdi = m (row down-counter)        %rbx = n
 *   %rdx = A row cursor (A + i*8n)     %r14 = row stride = 8*n
 *   %r12 = x base                      %r13 = y base
 *   %r15 = tmp cursor (tmp + i*8)
 *   %rcx/%rsi/%r8 = in-pass cursors    %r9 = remaining elements
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %rbx              /* n                     */
        movq    %rcx, %r12              /* x                     */
        movq    %r8,  %r13              /* y                     */
        movq    %r9,  %r15              /* tmp                   */
        movq    %rbx, %r14
        shlq    $3,   %r14              /* r14 = 8*n             */

        /* ---------------- Phase Z : y[0..n-1] = 0 ---------------- */
        vxorpd  %ymm7, %ymm7, %ymm7
        movq    %r13, %rsi              /* cursor into y         */
        movq    %rbx, %rcx              /* remaining elements    */
        cmpq    $4, %rcx
        jb      .LZ2
.LZ4:
        vmovupd %ymm7, (%rsi)           /* 4 doubles             */
        addq    $32, %rsi
        subq    $4,  %rcx
        cmpq    $4,  %rcx
        jae     .LZ4
.LZ2:
        cmpq    $2, %rcx
        jb      .LZ1
        vmovupd %xmm7, (%rsi)           /* 2 doubles             */
        addq    $16, %rsi
        subq    $2,  %rcx
.LZ1:
        testq   %rcx, %rcx
        jz      .LZD
        vmovsd  %xmm7, (%rsi)           /* 1 double              */
.LZD:

        /* ---------------- row loop: i = 0 .. m-1 ---------------- */
        testq   %rdi, %rdi
        jz      .Lend
.Lrow:

        /* -------- Pass 1 : tmp[i] = sum_j A[i*n+j] * x[j] -------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rdx, %rcx              /* A cursor              */
        movq    %r12, %rsi              /* x cursor              */
        movq    %rbx, %r9               /* count = n             */

        cmpq    $16, %r9
        jb      .LP1v
.LP1u:                                  /* 4 vectors per pass    */
        vmovupd (%rcx),       %ymm4
        vmovupd (%rsi),       %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(%rcx),     %ymm4
        vmovupd 32(%rsi),     %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd 64(%rcx),     %ymm4
        vmovupd 64(%rsi),     %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd 96(%rcx),     %ymm4
        vmovupd 96(%rsi),     %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $128, %rcx
        addq    $128, %rsi
        subq    $16,  %r9
        cmpq    $16,  %r9
        jae     .LP1u
.LP1v:                                  /* 1 vector per pass     */
        cmpq    $4, %r9
        jb      .LP1t2
.LP1v0:
        vmovupd (%rcx), %ymm4
        vmovupd (%rsi), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rcx
        addq    $32, %rsi
        subq    $4,  %r9
        cmpq    $4,  %r9
        jae     .LP1v0
.LP1t2:                                 /* 2-wide tail           */
        vxorpd  %xmm6, %xmm6, %xmm6
        vxorpd  %xmm7, %xmm7, %xmm7
        cmpq    $2, %r9
        jb      .LP1t1
        vmovupd (%rcx), %xmm4
        vmovupd (%rsi), %xmm5
        vmulpd  %xmm5, %xmm4, %xmm4
        vaddpd  %xmm4, %xmm6, %xmm6
        addq    $16, %rcx
        addq    $16, %rsi
        subq    $2,  %r9
.LP1t1:                                 /* 1-wide tail           */
        cmpq    $1, %r9
        jb      .LP1red
        vmovsd  (%rcx), %xmm4
        vmovsd  (%rsi), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7
.LP1red:                                /* horizontal reduction  */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* add high 128-bit lane */
        vaddpd  %xmm6, %xmm0, %xmm0     /* fold 2-wide tail      */
        vhaddpd %xmm0, %xmm0, %xmm0     /* lo + hi               */
        vaddsd  %xmm7, %xmm0, %xmm0     /* fold 1-wide tail      */
        vmovsd  %xmm0, (%r15)           /* tmp[i] = dot(.)       */

        /* -------- Pass 2 : y[j] += A[i*n+j] * tmp[i] -------- */
        vbroadcastsd (%r15), %ymm0       /* broadcast tmp[i]     */
        movq    %rdx, %rcx              /* A cursor              */
        movq    %r13, %r8               /* y cursor              */
        movq    %rbx, %r9               /* count = n             */

        cmpq    $8, %r9
        jb      .LP2v
.LP2u:                                  /* 2 vectors per pass    */
        vmovupd (%rcx),   %ymm4
        vmovupd 32(%rcx), %ymm6
        vmovupd (%r8),    %ymm5
        vmovupd 32(%r8),  %ymm7
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r8)
        vmulpd  %ymm0, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm7, %ymm7
        vmovupd %ymm7, 32(%r8)
        addq    $64, %rcx
        addq    $64, %r8
        subq    $8,  %r9
        cmpq    $8,  %r9
        jae     .LP2u
.LP2v:
        cmpq    $4, %r9
        jb      .LP2t2
.LP2v0:
        vmovupd (%rcx), %ymm4
        vmovupd (%r8),  %ymm5
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r8)
        addq    $32, %rcx
        addq    $32, %r8
        subq    $4,  %r9
        cmpq    $4,  %r9
        jae     .LP2v0
.LP2t2:                                 /* 2-wide tail (VEX-128) */
        cmpq    $2, %r9
        jb      .LP2t1
        vmovupd (%rcx), %xmm4
        vmovupd (%r8),  %xmm5
        vmulpd  %xmm0, %xmm4, %xmm4
        vaddpd  %xmm4, %xmm5, %xmm5
        vmovupd %xmm5, (%r8)
        addq    $16, %rcx
        addq    $16, %r8
        subq    $2,  %r9
.LP2t1:                                 /* 1-wide tail           */
        cmpq    $1, %r9
        jb      .Lrowend
        vmovsd  (%rcx), %xmm4
        vmovsd  (%r8),  %xmm5
        vmulsd  %xmm0, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r8)

.Lrowend:
        addq    %r14, %rdx              /* next row of A         */
        addq    $8,   %r15              /* next tmp[i]           */
        decq    %rdi
        jnz     .Lrow

.Lend:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
