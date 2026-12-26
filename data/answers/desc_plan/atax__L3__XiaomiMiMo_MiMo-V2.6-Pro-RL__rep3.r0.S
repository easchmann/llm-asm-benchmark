/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * tmp = A * x   (m rows -> tmp[i] = sum_j A[i*n+j]*x[j])
 * y   = A^T*tmp (n cols -> y[j]   = sum_i tmp[i]*A[i*n+j])
 *
 * System V AMD64 ABI:  rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- Phase 0: derived values -------------------------------- */
        movq    %rsi, %r11
        shlq    $3, %r11                /* r11 = STRIDE = 8*n bytes     */
        movq    %rsi, %r10
        andq    $3, %r10                /* r10 = R = n & 3 (tail count) */

        /* ---- Phase 1: tmp = A * x ----------------------------------- */
        movq    %rdi, %r12              /* row counters = m rows        */
        movq    %rdx, %rbx              /* pRow  = A                    */
        movq    %r9,  %rbp              /* pTmp  = tmp                  */

        .p2align 4
.Lrow:
        movq    %rbx, %r13              /* pA = beginning of row i      */
        movq    %rcx, %r14              /* pX = x                       */
        vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator           */
        vxorpd  %xmm1, %xmm1, %xmm1     /* scalar tail accumulator      */

        movq    %rsi, %r15
        shrq    $2, %r15                /* V = n >> 2 chunks of 4       */
        testq   %r15, %r15
        jz      .Lrowtail

        .p2align 4
.Lvec:
        vmovupd (%r13), %ymm2           /* A[i*n + 4c .. 4c+3]          */
        vmovupd (%r14), %ymm3           /* x[4c .. 4c+3]                */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %r13
        addq    $32, %r14
        decq    %r15
        jnz     .Lvec

.Lrowtail:
        movq    %r10, %rax              /* R = n & 3 scalars            */
        testq   %rax, %rax
        jz      .Lrowreduce

        .p2align 4
.Lsc:
        vmovsd  (%r13), %xmm2
        vmulsd  (%r14), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        addq    $8, %r13
        addq    $8, %r14
        decq    %rax
        jnz     .Lsc

.Lrowreduce:
        /* horizontal reduction of ymm0 into one double, plus tail      */
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0     /* two 2-lane partial sums      */
        vunpckhpd %xmm0, %xmm0, %xmm2   /* xmm2[0] = xmm0[1]            */
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm1, %xmm0, %xmm0     /* plus scalar tail sum         */
        vmovsd  %xmm0, (%rbp)           /* tmp[i]                       */
        addq    $8, %rbp

        addq    %r11, %rbx              /* next row of A                */
        decq    %r12
        jnz     .Lrow

        /* ---- Phase 2: y = A^T * tmp --------------------------------- */
        movq    %rsi, %r12
        shrq    $2, %r12                /* V = n >> 2 column blocks     */
        movq    %r8,  %rbx              /* pY    = y                    */
        movq    %rdx, %r14              /* pAblk = A                    */
        testq   %r12, %r12
        jz      .Ltailcols

        .p2align 4
.Lblock:
        vxorpd  %ymm0, %ymm0, %ymm0     /* fresh accumulator per block  */
        movq    %r14, %r13              /* pA = A[i*n + 4b]             */
        movq    %r9,  %rbp              /* pTmp = tmp                   */
        movq    %rdi, %rax              /* m rows                       */

        .p2align 4
.Lbrow:
        vbroadcastsd (%rbp), %ymm1      /* splat tmp[i]                 */
        vmovupd (%r13), %ymm2           /* 4 adjacent columns of A      */
        vmulpd  %ymm2, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    %r11, %r13              /* next row (stride = 8*n)      */
        addq    $8, %rbp                /* next tmp element             */
        decq    %rax
        jnz     .Lbrow

        vmovupd %ymm0, (%rbx)           /* y[4b .. 4b+3]                */
        addq    $32, %rbx
        addq    $32, %r14
        decq    %r12
        jnz     .Lblock

.Ltailcols:
        movq    %r10, %r15              /* R = n & 3 tail columns       */
        testq   %r15, %r15
        jz      .Ldone

        .p2align 4
.Lcol:
        vxorpd  %xmm3, %xmm3, %xmm3     /* fresh accumulator per column */
        movq    %r14, %r13              /* pA = A[i*n + j]              */
        movq    %r9,  %rbp              /* pTmp = tmp                   */
        movq    %rdi, %rax              /* m rows                       */

        .p2align 4
.Lcrow:
        vmovsd  (%rbp), %xmm1
        vmulsd  (%r13), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        addq    %r11, %r13
        addq    $8, %rbp
        decq    %rax
        jnz     .Lcrow

        vmovsd  %xmm3, (%rbx)           /* y[j]                         */
        addq    $8, %rbx
        addq    $8, %r14                /* next tail column of A        */
        decq    %r15
        jnz     .Lcol

.Ldone:
        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
