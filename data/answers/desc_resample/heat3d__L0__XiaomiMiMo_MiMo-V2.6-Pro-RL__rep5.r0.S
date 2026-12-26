/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Array X: element (i,j,k) -> X[(i*n + j)*n + k], k is contiguous in memory.
 *
 * Two sweeps are performed per time step, alternating the roles of A and B.
 * Interior elements (1 <= i,j,k <= n-2) are written, boundaries are untouched.
 *
 * Scaling with 0.125 is applied after the three differences have been formed,
 * exactly matching the C expression
 *      0.125*(X[i+1]-2*X[i]+X[i-1]) + 0.125*(...) + 0.125*(...) + X[i]
 * in evaluation order ((p1+p2)+p3)+centre.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
        .p2align 4
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp

        testq   %rdi, %rdi
        jle     .Ldone

        leaq    0(,%rsi,8), %rbp            /* rbp = 8*n      row bytes     */
        movq    %rbp, %r14
        imulq   %rsi, %r14                  /* r14 = 8*n*n    plane bytes   */
        movq    %rsi, %r15                  /* r15 = n                     */
        movq    %rdx, %r12                  /* r12 = src                   */
        movq    %rcx, %r13                  /* r13 = dst                   */
        leaq    (%rdi,%rdi), %rax
        movq    %rax, 0(%rsp)               /* sweeps remaining = 2*tsteps */
        movq    %rcx, %rax
        subq    %rdx, %rax
        movq    %rax, 16(%rsp)              /* delta = dst - src           */

        vbroadcastsd .LC0(%rip), %ymm8      /* 0.125 in all 4 lanes        */

        .p2align 4
.Lsweep:
        movq    %r15, %rax
        subq    $2, %rax
        movq    %rax, 8(%rsp)               /* remaining i iterations = n-2*/
        leaq    (%r12,%r14), %rbx           /* row (i=1,j=1) base in src   */
        leaq    (%rbx,%rbp), %rbx

/*
 * register map inside the sweep
 *   r15 = n        rbp = 8*n        r14 = 8*n*n      r12 = src   r13 = dst
 *   rbx = base address of source row (i,j,0)
 *   r9  = j loop counter
 *   rcx = centre element (k = 1)          rax = destination element (k = 1)
 *   rsi = row (i,   j-1, 1)               rdx = row (i,   j+1, 1)
 *   rdi = row (i+1, j  , 1)               r8  = row (i-1, j  , 1)
 *   r10 = last k start of an 8-wide step  r11 = address of last element k=n-2
 */
        .p2align 4
.Li_loop:
        movq    %r15, %r9
        subq    $2, %r9                     /* j iterations = n-2          */

        .p2align 4
.Lj_loop:
        leaq    8(%rbx), %rcx               /* centre, k = 1              */
        movq    16(%rsp), %rax
        leaq    8(%rbx,%rax), %rax          /* dst, k = 1                 */
        leaq    8(%rbx,%rbp), %rdx          /* row j+1                    */
        leaq    8(%rbx), %rsi
        subq    %rbp, %rsi                  /* row j-1                    */
        leaq    8(%rbx,%r14), %rdi          /* plane i+1                  */
        leaq    8(%rbx), %r8
        subq    %r14, %r8                   /* plane i-1                  */
        leaq    -72(%rbx,%rbp), %r10        /* 8-wide steps stop here     */
        leaq    -16(%rbx,%rbp), %r11        /* last k element (k = n-2)   */

        cmpq    %r10, %rcx
        ja      .Lk_scalar_test

        .p2align 4
.Lk_vec:
        /* ---- first group of 4 values ------------------------------- */
        vmovupd (%rcx),     %ymm0           /* centre                     */
        vmovupd -8(%rcx),   %ymm2           /* k-1                        */
        vmovupd 8(%rcx),    %ymm3           /* k+1                        */
        vmovupd (%rsi),     %ymm1           /* j-1                        */
        vmovupd (%rdx),     %ymm4           /* j+1                        */
        vmovupd (%rdi),     %ymm5           /* i+1                        */
        vmovupd (%r8),      %ymm6           /* i-1                        */
        /* ---- second group of 4 values ------------------------------ */
        vmovupd 32(%rcx),   %ymm9
        vmovupd 24(%rcx),   %ymm11
        vmovupd 40(%rcx),   %ymm12
        vmovupd 32(%rsi),   %ymm10
        vmovupd 32(%rdx),   %ymm13
        vmovupd 32(%rdi),   %ymm14
        vmovupd 32(%r8),    %ymm15

        /* group 1 */
        vaddpd  %ymm0, %ymm0, %ymm7         /* 2*centre                   */
        vsubpd  %ymm7, %ymm5, %ymm5         /* i+1 - 2c                   */
        vaddpd  %ymm6, %ymm5, %ymm5         /*      + i-1                 */
        vsubpd  %ymm7, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm4, %ymm4
        vsubpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm8, %ymm5, %ymm5
        vmulpd  %ymm8, %ymm4, %ymm4
        vmulpd  %ymm8, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm0, %ymm5, %ymm5
        vmovupd %ymm5, (%rax)

        /* group 2 */
        vaddpd  %ymm9, %ymm9, %ymm7
        vsubpd  %ymm7, %ymm14, %ymm14
        vaddpd  %ymm15, %ymm14, %ymm14
        vsubpd  %ymm7, %ymm13, %ymm13
        vaddpd  %ymm10, %ymm13, %ymm13
        vsubpd  %ymm7, %ymm12, %ymm12
        vaddpd  %ymm11, %ymm12, %ymm12
        vmulpd  %ymm8, %ymm14, %ymm14
        vmulpd  %ymm8, %ymm13, %ymm13
        vmulpd  %ymm8, %ymm12, %ymm12
        vaddpd  %ymm13, %ymm14, %ymm14
        vaddpd  %ymm12, %ymm14, %ymm14
        vaddpd  %ymm9, %ymm14, %ymm14
        vmovupd %ymm14, 32(%rax)

        addq    $64, %rcx
        addq    $64, %rax
        addq    $64, %rsi
        addq    $64, %rdx
        addq    $64, %rdi
        addq    $64, %r8
        cmpq    %r10, %rcx
        jbe     .Lk_vec

        .p2align 4
.Lk_scalar_test:
        cmpq    %r11, %rcx
        ja      .Lj_next

        .p2align 4
.Lk_scalar:
        vmovsd  (%rcx),     %xmm0           /* centre                     */
        vaddsd  %xmm0, %xmm0, %xmm7         /* 2*centre                   */
        vmovsd  (%rdi),     %xmm5           /* i+1                        */
        vsubsd  %xmm7, %xmm5, %xmm5
        vmovsd  (%r8),      %xmm6           /* i-1                        */
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  (%rdx),     %xmm4           /* j+1                        */
        vsubsd  %xmm7, %xmm4, %xmm4
        vmovsd  (%rsi),     %xmm1           /* j-1                        */
        vaddsd  %xmm1, %xmm4, %xmm4
        vmovsd  8(%rcx),    %xmm3           /* k+1                        */
        vsubsd  %xmm7, %xmm3, %xmm3
        vmovsd  -8(%rcx),   %xmm2           /* k-1                        */
        vaddsd  %xmm2, %xmm3, %xmm3
        vmulsd  %xmm8, %xmm5, %xmm5
        vmulsd  %xmm8, %xmm4, %xmm4
        vmulsd  %xmm8, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm0, %xmm5, %xmm5
        vmovsd  %xmm5, (%rax)

        addq    $8, %rcx
        addq    $8, %rax
        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %rdi
        addq    $8, %r8
        cmpq    %r11, %rcx
        jbe     .Lk_scalar

.Lj_next:
        addq    %rbp, %rbx                  /* next j row                 */
        decq    %r9
        jnz     .Lj_loop

        leaq    (%rbx,%rbp,2), %rbx         /* -> (i+1, j=1) row base     */
        decq    8(%rsp)
        jnz     .Li_loop

        /* one sweep finished: swap source/destination and continue      */
        xchgq   %r12, %r13
        negq    16(%rsp)                    /* delta = dst - src flips    */
        decq    0(%rsp)
        jnz     .Lsweep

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

        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.LC0:
        .double 0.125
