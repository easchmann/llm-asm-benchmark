/*
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D, double *G);
 *
 *  System V AMD64 ABI:
 *      rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 *      A = 8(%rsp), B = 16(%rsp), F = 24(%rsp), C = 32(%rsp),
 *      D = 40(%rsp), G = 48(%rsp)          (entry value of %rsp)
 *
 *  Computes  E = A*B,  F = C*D,  G = E*F  with row-major matrices.
 *
 *  rdi..r8 and r9 are never modified, so the sizes and the pointer E
 *  stay valid for all three products.  After the six pushes (48 bytes)
 *  the stack arguments are at A = 56(%rsp), B = 64(%rsp), F = 72(%rsp),
 *  C = 80(%rsp), D = 88(%rsp), G = 96(%rsp).
 */

        .text

/*
 * MATMUL psrc, rsrc, qsrc, xsrc, ysrc, zsrc
 *      X(p x q) = Y(p x r) * Z(r x q)   (row-major, unaligned access)
 *      psrc / rsrc / qsrc : registers holding p, r and q
 *      xsrc / ysrc / zsrc : base pointers of X, Y and Z
 *
 *  rbx = rows of X still left      r11 = q   r10 = q & -4
 *  rbp = elements of the inner k loop still left
 *  r13 = row i of X, r14 = row i of Y, r12 = start of Z,
 *  r15 = current row of Z, rax = column index
 */
        .macro  MATMUL psrc, rsrc, qsrc, xsrc, ysrc, zsrc
        movq    \xsrc, %r13
        movq    \ysrc, %r14
        movq    \zsrc, %r12
        movq    \psrc, %rbx
        movq    \qsrc, %r11
        movq    \qsrc, %r10
        andq    $-4, %r10

11:     movq    %r12, %r15              /* Z row pointer restarts   */
        movq    \rsrc, %rbp
        xorl    %eax, %eax
        testq   %r10, %r10
        jz      3f
1:      vmovupd %ymm5, (%r13,%rax,8)    /* X[i][j..] = 0.0          */
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      1b
3:      cmpq    %r11, %rax
        jae     6f
4:      vmovsd  %xmm5, (%r13,%rax,8)
        incq    %rax
        cmpq    %r11, %rax
        jb      4b

6:      vmovsd  (%r14), %xmm3           /* scalar  Y[i][k]          */
        vbroadcastsd (%r14), %ymm0      /* vector  Y[i][k]          */
        xorl    %eax, %eax
        testq   %r10, %r10
        jz      7f
5:      vmulpd  (%r15,%rax,8), %ymm0, %ymm1     /* Y * Z[k][j]     */
        vmovupd (%r13,%rax,8), %ymm2            /* X[i][j] (old)   */
        vaddpd  %ymm1, %ymm2, %ymm2             /* old + product   */
        vmovupd %ymm2, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      5b
7:      cmpq    %r11, %rax
        jae     9f
10:     vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm4, %xmm3, %xmm4             /* Y * Z[k][j]     */
        vmovsd  (%r13,%rax,8), %xmm2            /* X[i][j] (old)   */
        vaddsd  %xmm4, %xmm2, %xmm2             /* old + product   */
        vmovsd  %xmm2, (%r13,%rax,8)
        incq    %rax
        cmpq    %r11, %rax
        jb      10b

9:      addq    $8, %r14                        /* next element of Y row */
        leaq    (%r15,%r11,8), %r15             /* next row of Z         */
        decq    %rbp
        jnz     6b
        leaq    (%r13,%r11,8), %r13             /* next row of X         */
        decq    %rbx
        jnz     11b
        .endm


        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vxorpd  %ymm5, %ymm5, %ymm5

        /* E (ni x nj) = A (ni x nk) * B (nk x nj) */
        MATMUL  %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

        /* F (nj x nl) = C (nj x nm) * D (nm x nl) */
        MATMUL  %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

        /* G (ni x nl) = E (ni x nj) * F (nj x nl) */
        MATMUL  %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
