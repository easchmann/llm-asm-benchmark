        .text
        .p2align 4
        .globl  cholesky
        .type   cholesky, @function
/*
 * long cholesky(long n, double *A);
 *
 * In-place Cholesky factorisation of the n x n row-major matrix A,
 * storing L in the lower triangle of A.
 *
 * All arithmetic is performed exactly in the order of the reference
 * source, so the results are bit-identical to the C implementation
 * (sequential accumulation order is preserved everywhere; no AVX
 * re-association, no FMA).
 *
 * Registers
 *   r12 = A (base)
 *   r15 = row stride in bytes = 8*n
 *   r13 = A + n*stride          (one past the last row)
 *   rbx = A + j*stride          (first row of the current j)
 *   r10 = 8*j
 *   rdi = &A[j*n + j]           (diagonal element of the current j)
 *   r14 = j                     (needed for the return value j+1)
 *   xmm7 = d = sqrt(d)
 */
cholesky:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %r12              /* r12 = A                         */
        movq    %rdi, %rax              /* rax = n                         */
        shlq    $3, %rax                /* rax = 8*n                       */
        movq    %rax, %r15              /* r15 = stride = 8*n              */
        imulq   %rdi, %rax              /* rax = 8*n*n                     */
        leaq    (%r12,%rax), %r13       /* r13 = A + n*stride = end        */
        xorl    %r14d, %r14d            /* j = 0                           */
        xorl    %r10d, %r10d            /* 8*j = 0                         */
        movq    %r12, %rbx              /* rbx = A + j*stride              */

/* ------------------------------------------------------------------ */
        .p2align 4
.Lj_loop:
        cmpq    %r13, %rbx              /* j < n ?                         */
        jae     .Lret_ok

        leaq    (%rbx,%r10), %rdi       /* rdi = &A[j*n + j]               */
        vmovsd  (%rdi), %xmm0           /* d = A[j*n+j]                    */

        /* d -= A[j*n+k]^2  for k = 0 .. j-1 (strictly in this order)    */
        cmpq    %rbx, %rdi              /* j == 0 ?                        */
        jbe     .Ldiag_done
        movq    %rbx, %rcx
.Ldiag_loop:
        vmovsd  (%rcx), %xmm1
        addq    $8, %rcx
        vmulsd  %xmm1, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        cmpq    %rcx, %rdi
        ja      .Ldiag_loop
.Ldiag_done:

        /* if (!(d > 0.0))  return j + 1;                                */
        vpxor   %xmm2, %xmm2, %xmm2     /* +0.0                            */
        vucomisd %xmm2, %xmm0           /* d ? 0.0                         */
        jbe     .Lret_fail              /* not above -> fail (also NaN)    */

        vsqrtsd %xmm0, %xmm0, %xmm0     /* d = sqrt(d)                     */
        vmovsd  %xmm0, (%rdi)           /* A[j*n+j] = d                    */
        vmovapd %xmm0, %xmm7            /* keep d for the divisions        */

        /* -------------------------------- rows i = j+1 .. n-1 -------- */
        leaq    (%rbx,%r15), %r8        /* r8 = &A[(j+1)*n]                */

        .p2align 4
.Lblock_loop:
        leaq    (%r8,%r15,4), %rax      /* end of a 4 row block            */
        cmpq    %r13, %rax
        ja      .Lrow_tail              /* fewer than 4 rows left          */

        /* 4 rows processed together; the accumulators of different rows */
        /* are independent, so interleaving them keeps every row's        */
        /* operation order exactly as in the C source.                    */
        leaq    (%r8,%r15), %r11
        leaq    (%r11,%r15,2), %r11     /* base of 4th row of the block    */

        leaq    (%r8,%r10), %rax        /* &A[i*n+j] of the 1st row        */
        vmovsd  (%rax), %xmm1           /* s0 = A[i*n + j]                 */
        vmovsd  (%rax,%r15), %xmm2      /* s1                              */
        vmovsd  (%rax,%r15,2), %xmm3    /* s2                              */
        vmovsd  (%r11,%r10), %xmm4      /* s3                              */

        movq    %rbx, %rcx              /* k stream of row j               */
        movq    %r8,  %rdx              /* k stream of 1st row of block    */
        cmpq    %rcx, %rdi
        jbe     .Lblock_k_done
.Lblock_k_loop:
        vmovsd  (%rcx), %xmm5           /* q = A[j*n + k]                  */
        vmulsd  (%rdx), %xmm5, %xmm0    /* A[i*n+k] * q                    */
        vsubsd  %xmm0, %xmm1, %xmm1
        vmulsd  (%rdx,%r15), %xmm5, %xmm0
        vsubsd  %xmm0, %xmm2, %xmm2
        vmulsd  (%rdx,%r15,2), %xmm5, %xmm0
        vsubsd  %xmm0, %xmm3, %xmm3
        vmulsd  (%r11), %xmm5, %xmm0
        vsubsd  %xmm0, %xmm4, %xmm4
        addq    $8, %rcx
        addq    $8, %rdx
        addq    $8, %r11
        cmpq    %rcx, %rdi
        ja      .Lblock_k_loop
.Lblock_k_done:
        /* after the loop rdx and r11 point at the column j of their row  */
        vdivsd  %xmm7, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx)
        vdivsd  %xmm7, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%r15)
        vdivsd  %xmm7, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx,%r15,2)
        vdivsd  %xmm7, %xmm4, %xmm4
        vmovsd  %xmm4, (%r11)

        leaq    (%r8,%r15,4), %r8       /* next 4 rows                     */
        jmp     .Lblock_loop

        /* ---------------------------- remaining 0..3 rows ------------ */
.Lrow_tail:
        cmpq    %r13, %r8
        jae     .Lj_next

        leaq    (%r8,%r10), %rax        /* &A[i*n + j]                     */
        vmovsd  (%rax), %xmm1           /* s = A[i*n + j]                  */
        movq    %rbx, %rcx              /* k stream of row j               */
        movq    %r8,  %rdx              /* k stream of row i               */
        cmpq    %rcx, %rdi
        jbe     .Ltail_k_done
.Ltail_k_loop:
        vmovsd  (%rcx), %xmm2           /* q = A[j*n + k]                  */
        vmulsd  (%rdx), %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        addq    $8, %rcx
        addq    $8, %rdx
        cmpq    %rcx, %rdi
        ja      .Ltail_k_loop
.Ltail_k_done:
        vdivsd  %xmm7, %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)

        addq    %r15, %r8               /* next row                        */
        jmp     .Lrow_tail

/* ------------------------------------------------------------------ */
.Lj_next:
        addq    %r15, %rbx              /* row j+1                         */
        addq    $8,  %r10               /* 8*(j+1)                         */
        incq    %r14                    /* j++                             */
        jmp     .Lj_loop

.Lret_ok:
        xorl    %eax, %eax              /* return 0                        */
        jmp     .Lret

.Lret_fail:
        leaq    1(%r14), %rax           /* return j+1                      */

.Lret:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits
