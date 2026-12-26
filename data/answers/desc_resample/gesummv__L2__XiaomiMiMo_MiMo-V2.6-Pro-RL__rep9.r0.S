/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 *   y = alpha * A * x + beta * B * x
 *
 * A and B are n x n matrices in row-major order; tmp, x and y have n
 * elements.  tmp[i] receives the intermediate value (A*x)[i].
 *
 * System V AMD64 argument registers:
 *   rdi = n,  xmm0 = alpha,  xmm1 = beta
 *   rsi = A,  rdx = B,  rcx = tmp,  r8 = x,  r9 = y
 *
 * Register usage inside the function:
 *   rbx  = n                       r12 = x (base pointer)
 *   r13  = tmp (running pointer)   r14 = y (running pointer)
 *   r15  = row index i
 *   rsi  = A pointer (advances n doubles per row, exactly)
 *   rdx  = B pointer (advances n doubles per row, exactly)
 *   r8   = x pointer within the current row
 *   r9   = elements still to be processed in the current row
 *   xmm14 = alpha,  xmm15 = beta
 *   ymm0/ymm2 = accumulators for A*x,  ymm1/ymm3 = accumulators for B*x
 *   ymm4..ymm9 = loads / scratch
 */

        .text
        .globl  gesummv
        .type   gesummv, @function

gesummv:
        vmovapd %xmm0, %xmm14           /* xmm14 = alpha               */
        vmovapd %xmm1, %xmm15           /* xmm15 = beta                */

        testq   %rdi, %rdi
        jle     .Ldone                   /* n <= 0: nothing to do        */

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* rbx  = n                    */
        movq    %r8,  %r12              /* r12  = x base               */
        movq    %rcx, %r13              /* r13  = tmp running ptr      */
        movq    %r9,  %r14              /* r14  = y running ptr        */
        xorl    %r15d, %r15d            /* r15  = row index i          */

        /* ---- next row ------------------------------------------------ */
.Lrow:
        vxorpd  %ymm0, %ymm0, %ymm0     /* aacc0 = 0                   */
        vxorpd  %ymm1, %ymm1, %ymm1     /* bacc0 = 0                   */
        vxorpd  %ymm2, %ymm2, %ymm2     /* aacc1 = 0                   */
        vxorpd  %ymm3, %ymm3, %ymm3     /* bacc1 = 0                   */

        movq    %rbx, %r9               /* remaining = n               */
        movq    %r12, %r8               /* x ptr = x base              */

        cmpq    $8, %r9
        jb      .Lrow_4

        /* ---- 8 elements per iteration (A and B both) ----------------- */
.Lrow_8:
        vmovupd (%rsi), %ymm4           /* A row, first 4 doubles      */
        vmovupd 32(%rsi), %ymm5         /* A row, next  4 doubles      */
        vmovupd (%rdx), %ymm6           /* B row, first 4 doubles      */
        vmovupd 32(%rdx), %ymm7         /* B row, next  4 doubles      */
        vmovupd (%r8), %ymm8            /* x, first 4 doubles          */
        vmovupd 32(%r8), %ymm9          /* x, next  4 doubles          */

        vmulpd  %ymm8, %ymm4, %ymm4
        vmulpd  %ymm9, %ymm5, %ymm5
        vmulpd  %ymm8, %ymm6, %ymm6
        vmulpd  %ymm9, %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0     /* aacc0 += A0*x0              */
        vaddpd  %ymm5, %ymm2, %ymm2     /* aacc1 += A1*x1              */
        vaddpd  %ymm6, %ymm1, %ymm1     /* bacc0 += B0*x0              */
        vaddpd  %ymm7, %ymm3, %ymm3     /* bacc1 += B1*x1              */

        addq    $64, %rsi
        addq    $64, %rdx
        addq    $64, %r8
        subq    $8, %r9
        cmpq    $8, %r9
        jae     .Lrow_8

        /* ---- 4 elements (at most one iteration) --------------------- */
.Lrow_4:
        cmpq    $4, %r9
        jb      .Lrow_tail

        vmovupd (%rsi), %ymm4
        vmovupd (%rdx), %ymm5
        vmovupd (%r8),  %ymm6

        vmulpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm6, %ymm5, %ymm5

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1

        addq    $32, %rsi
        addq    $32, %rdx
        addq    $32, %r8
        subq    $4, %r9

        /* ---- scalar tail: 0 .. 3 elements --------------------------- */
.Lrow_tail:
        testq   %r9, %r9
        jz      .Lrow_reduce

.Lrow_tail_loop:
        vmovsd  (%rsi), %xmm4
        vmovsd  (%rdx), %xmm5
        vmovsd  (%r8),  %xmm6

        vmulsd  %xmm6, %xmm4, %xmm4
        vmulsd  %xmm6, %xmm5, %xmm5

        vaddsd  %xmm4, %xmm0, %xmm0     /* lane 0 accumulates tail     */
        vaddsd  %xmm5, %xmm1, %xmm1

        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %r8
        decq    %r9
        jnz     .Lrow_tail_loop

        /* ---- horizontal reduction and store ------------------------- */
.Lrow_reduce:
        vaddpd  %ymm2, %ymm0, %ymm0     /* sum A*x partials             */
        vaddpd  %ymm3, %ymm1, %ymm1     /* sum B*x partials             */

        vextractf128 $1, %ymm0, %xmm4
        vextractf128 $1, %ymm1, %xmm5
        vaddpd  %xmm4, %xmm0, %xmm0
        vaddpd  %xmm5, %xmm1, %xmm1

        vpermilpd $1, %xmm0, %xmm4
        vpermilpd $1, %xmm1, %xmm5
        vaddsd  %xmm4, %xmm0, %xmm0     /* scalar (A*x)[i]              */
        vaddsd  %xmm5, %xmm1, %xmm1     /* scalar (B*x)[i]              */

        vmovsd  %xmm0, (%r13)           /* tmp[i] = (A*x)[i]            */

        vmulsd  %xmm14, %xmm0, %xmm4    /* alpha * (A*x)[i]             */
        vmulsd  %xmm15, %xmm1, %xmm5    /* beta  * (B*x)[i]             */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14)           /* y[i]                         */

        addq    $8, %r13
        addq    $8, %r14
        incq    %r15
        cmpq    %rbx, %r15
        jb      .Lrow

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
