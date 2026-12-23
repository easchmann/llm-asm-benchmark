/* syrk(n, m, alpha, beta, C, A)
 *
 *     C(i,j) = beta * C(i,j) + alpha * sum_{k=0}^{m-1} A(i,k) * A(j,k),
 *                                                          for j <= i
 *
 * C is n x n and A is n x m, both stored row-major.  Only the lower triangle
 * of C (including the diagonal) is touched; everything above the diagonal is
 * left alone.
 *
 * For fixed (i,j) the products are formed and accumulated in exactly the same
 * order as in the reference loop (s = alpha*A(i,k) is rounded first, then
 * multiplied by A(j,k), rounded, and added to C(i,j), rounded), so the
 * produced values are bit-identical to it.  Vectorisation is applied across j
 * (8, then 4 columns at a time), which leaves each lane's k order unchanged.
 *
 * Register use
 *   Entry : %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta,
 *           %rdx = C, %rcx = A
 *   %rbp  = pointer to row i of C
 *   %r10  = end of the j loop of row i  (first element past the diagonal)
 *   %r11  = pointer to row i of A
 *   %r8   = 8*m  (row stride of A)
 *   %r9   = 8*n  (row stride of C)
 *   %rcx  = pointer to the C(i,j) currently being updated
 *   %rax  = pointer to row j of A  (j = first column of the current block)
 *   %rdi  = byte offset of k inside the rows  (0 .. 8*m)
 *   (%rsp)    = A base (row 0 of A), used to restart j at 0 for every i
 *   16(%rsp)  = number of rows still to do
 *   %ymm1 = beta in every lane
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp                   /* [rsp] = A base, 16(%rsp) = rows left */

        movq    %rdx, %rbp                  /* C row i                            */
        movq    %rcx, %r11                  /* A row i                            */
        movq    %rcx, (%rsp)                /* A base (row 0)                     */
        movq    %rdi, 16(%rsp)              /* rows left                          */
        leaq    0(,%rsi,8), %r8             /* 8*m  = row stride of A             */
        leaq    0(,%rdi,8), %r9             /* 8*n  = row stride of C             */
        vbroadcastsd %xmm1, %ymm1           /* beta in every lane                 */
        leaq    8(%rbp), %r10               /* j-loop end for row 0               */

.Lrow:
        movq    %rbp, %rcx                  /* C(i,j), j = 0                      */
        movq    (%rsp), %rax                /* A row j,  j = 0                    */

.Lblk_test:                                  /* 8 columns left to do?               */
        leaq    64(%rcx), %rdx
        cmpq    %r10, %rdx
        ja      .L4_test

        leaq    (%rax,%r8,1), %rdx          /* A row j+1                          */
        leaq    (%rax,%r8,2), %r12          /* A row j+2                          */
        leaq    (%rdx,%r8,2), %r13          /* A row j+3                          */
        leaq    (%rax,%r8,4), %r14          /* A row j+4                          */
        leaq    (%r14,%r8,1), %r15          /* A row j+5                          */
        leaq    (%r12,%r8,4), %rbx          /* A row j+6                          */
        leaq    (%rbx,%r8,1), %rsi          /* A row j+7                          */

        vmovupd  (%rcx), %ymm2              /* C(i, j .. j+3)                     */
        vmovupd  32(%rcx), %ymm3            /* C(i, j+4 .. j+7)                   */
        vmulpd   %ymm1, %ymm2, %ymm2        /* * beta                             */
        vmulpd   %ymm1, %ymm3, %ymm3

        xorq     %rdi, %rdi                 /* byte offset of k                   */
.Lk8:
        vmulsd   (%r11,%rdi,1), %xmm0, %xmm4    /* s = alpha * A(i,k)            */
        vbroadcastsd %xmm4, %ymm4

        vmovsd   (%rax,%rdi,1), %xmm5           /* A(j,k)    A(j+1,k)            */
        vmovsd   (%rdx,%rdi,1), %xmm6
        vunpcklpd %xmm6, %xmm5, %xmm5           /* [A(j,k)   A(j+1,k)]           */
        vmovsd   (%r12,%rdi,1), %xmm7           /* A(j+2,k)  A(j+3,k)            */
        vmovsd   (%r13,%rdi,1), %xmm8
        vunpcklpd %xmm8, %xmm7, %xmm7           /* [A(j+2,k) A(j+3,k)]           */
        vinsertf128 $1, %xmm7, %ymm5, %ymm5

        vmovsd   (%r14,%rdi,1), %xmm9           /* A(j+4,k)  A(j+5,k)            */
        vmovsd   (%r15,%rdi,1), %xmm10
        vunpcklpd %xmm10, %xmm9, %xmm9          /* [A(j+4,k) A(j+5,k)]           */
        vmovsd   (%rbx,%rdi,1), %xmm11          /* A(j+6,k)  A(j+7,k)            */
        vmovsd   (%rsi,%rdi,1), %xmm12
        vunpcklpd %xmm12, %xmm11, %xmm11        /* [A(j+6,k) A(j+7,k)]           */
        vinsertf128 $1, %xmm11, %ymm9, %ymm9

        vmulpd   %ymm4, %ymm5, %ymm5
        vaddpd   %ymm5, %ymm2, %ymm2
        vmulpd   %ymm4, %ymm9, %ymm9
        vaddpd   %ymm9, %ymm3, %ymm3

        addq     $8, %rdi
        cmpq     %rdi, %r8
        jne      .Lk8

        vmovupd  %ymm2, (%rcx)
        vmovupd  %ymm3, 32(%rcx)
        leaq     (%rax,%r8,8), %rax          /* A row j+8 for the next block     */
        addq     $64, %rcx
        jmp      .Lblk_test

.L4_test:                                     /* 4 columns left to do?             */
        leaq     32(%rcx), %rdx
        cmpq     %r10, %rdx
        ja       .L1_test

        leaq     (%rax,%r8,1), %r12          /* A row j+1                         */
        leaq     (%rax,%r8,2), %r13          /* A row j+2                         */
        leaq     (%r13,%r8,1), %r14          /* A row j+3                         */

        vmovupd  (%rcx), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2

        xorq     %rdi, %rdi
.Lk4:
        vmulsd   (%r11,%rdi,1), %xmm0, %xmm4
        vbroadcastsd %xmm4, %ymm4

        vmovsd   (%rax,%rdi,1), %xmm5
        vmovsd   (%r12,%rdi,1), %xmm6
        vunpcklpd %xmm6, %xmm5, %xmm5        /* [A(j,k)   A(j+1,k)]              */
        vmovsd   (%r13,%rdi,1), %xmm7
        vmovsd   (%r14,%rdi,1), %xmm8
        vunpcklpd %xmm8, %xmm7, %xmm7        /* [A(j+2,k) A(j+3,k)]              */
        vinsertf128 $1, %xmm7, %ymm5, %ymm5

        vmulpd   %ymm4, %ymm5, %ymm5
        vaddpd   %ymm5, %ymm2, %ymm2

        addq     $8, %rdi
        cmpq     %rdi, %r8
        jne      .Lk4

        vmovupd  %ymm2, (%rcx)
        leaq     (%rax,%r8,4), %rax          /* A row j+4                         */
        addq     $32, %rcx

.L1_test:                                     /* 0..3 columns left                 */
        cmpq     %r10, %rcx
        jae      .Lrow_done

        vmulsd   (%rcx), %xmm1, %xmm2        /* C(i,j) * beta                     */
        xorq     %rdi, %rdi
.Lk1:
        vmulsd   (%r11,%rdi,1), %xmm0, %xmm3 /* alpha * A(i,k)                    */
        vmulsd   (%rax,%rdi,1), %xmm3, %xmm3 /* * A(j,k)                          */
        vaddsd   %xmm3, %xmm2, %xmm2
        addq     $8, %rdi
        cmpq     %rdi, %r8
        jne      .Lk1

        vmovsd   %xmm2, (%rcx)
        leaq     (%rax,%r8,1), %rax          /* A row j+1                         */
        addq     $8, %rcx
        jmp      .L1_test

.Lrow_done:
        addq     %r9, %rbp                   /* next row of C                     */
        leaq     8(%r10,%r9), %r10           /* end of the j loop of that row     */
        addq     %r8, %r11                   /* next row of A                     */
        decq     16(%rsp)
        jnz      .Lrow

        vzeroupper
        addq     $24, %rsp
        popq     %r15
        popq     %r14
        popq     %r13
        popq     %r12
        popq     %rbp
        popq     %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack, "", @progbits
