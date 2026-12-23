/*
 * mm3 - three chained matrix multiplications
 *
 *   E = A * B     (ni x nk) * (nk x nj)  ->  E is ni x nj
 *   F = C * D     (nj x nm) * (nm x nl)  ->  F is nj x nl
 *   G = E * F     (ni x nj) * (nj x nl)  ->  G is ni x nl
 *
 * All matrices are row-major.  E and F are used as scratch space, so their
 * contents on exit are irrelevant.  Every output element accumulates its
 * products in increasing inner index, exactly as a naive triple loop.
 *
 * Runtime entry (System V):
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 *   8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F, 32(%rsp) = C,
 *   40(%rsp) = D, 48(%rsp) = G
 */

        .text

        /* ----------------------------------------------------------------
         * prod P, R, Q
         *
         *   X = Y * Z
         *   X : p x q,   Y : p x r,   Z : r x q       (row major)
         *
         * On entry   %r13 = X,  %r14 = Y,  %r12 = Z
         * P, R, Q    are the registers holding p, r and q (read only).
         * On exit    %r13 = one past the last row of X,
         *            %r14 = one past the last row of Y.
         *
         * Uses %rbx (row counter), %rbp (k counter), %rax (byte offset in
         * the current row), %r10 (vector part length), %r11 (row length),
         * %r15 (row of Z).  The size registers and %r9 are never touched.
         * ---------------------------------------------------------------- */
        .macro  prod P, R, Q

        movq    %\Q, %r11
        shlq    $3, %r11                /* r11 = 8*q (row length in bytes)  */
        movq    %r11, %r10
        andq    $-32, %r10              /* r10 = 8*(q & -4), vector part    */
        movq    %\P, %rbx               /* rows left                        */

1:
        /* ---- zero row i of X --------------------------------------- */
        vxorpd  %ymm2, %ymm2, %ymm2
        xorl    %eax, %eax
        cmpq    %r10, %rax
        jae     3f
2:
        vmovupd %ymm2, (%r13,%rax)
        addq    $32, %rax
        cmpq    %r10, %rax
        jb      2b
3:
        cmpq    %r11, %rax
        jae     5f
4:
        vmovsd  %xmm2, (%r13,%rax)
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      4b

5:
        /* ---- X[i][j] += Y[i][k] * Z[k][j] for every k --------------- */
        movq    %r12, %r15              /* current row of Z               */
        movq    %\R, %rbp               /* k values left                  */
6:
        vbroadcastsd (%r14), %ymm0      /* broadcast Y[i][k]              */
        xorl    %eax, %eax
        cmpq    %r10, %rax
        jae     8f
7:
        vmovupd (%r15,%rax), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r13,%rax), %ymm1, %ymm1
        vmovupd %ymm1, (%r13,%rax)
        addq    $32, %rax
        cmpq    %r10, %rax
        jb      7b
8:
        cmpq    %r11, %rax
        jae     0f
9:
        vmovsd  (%r15,%rax), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r13,%rax), %xmm1, %xmm1
        vmovsd  %xmm1, (%r13,%rax)
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      9b
0:
        addq    $8, %r14                /* Y[i][k+1]                      */
        leaq    (%r15,%\Q,8), %r15      /* next row of Z                  */
        subq    $1, %rbp
        jnz     6b

        leaq    (%r13,%\Q,8), %r13      /* next row of X                  */
        subq    $1, %rbx
        jnz     1b

        .endm

        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* after the six pushes the stack arguments are at
           56(A) 64(B) 72(F) 80(C) 88(D) 96(G)                            */

        /* ---- E = A * B :  p = ni, r = nk, q = nj --------------------- */
        movq    %r9, %r13               /* X = E                          */
        movq    56(%rsp), %r14          /* Y = A                          */
        movq    64(%rsp), %r12          /* Z = B                          */
        prod    rdi, rdx, rsi

        /* ---- F = C * D :  p = nj, r = nm, q = nl --------------------- */
        movq    72(%rsp), %r13          /* X = F                          */
        movq    80(%rsp), %r14          /* Y = C                          */
        movq    88(%rsp), %r12          /* Z = D                          */
        prod    rsi, r8, rcx

        /* ---- G = E * F :  p = ni, r = nj, q = nl --------------------- */
        movq    96(%rsp), %r13          /* X = G                          */
        movq    %r9, %r14               /* Y = E                          */
        movq    72(%rsp), %r12          /* Z = F                          */
        prod    rdi, rsi, rcx

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section        .note.GNU-stack,"",@progbits
