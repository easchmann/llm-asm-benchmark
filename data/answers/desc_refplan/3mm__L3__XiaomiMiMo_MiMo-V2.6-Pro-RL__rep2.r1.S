/*
 * mm3 - G = (A * B) * (C * D), all matrices stored row-major.
 *
 * System V AMD64 arguments:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 *   8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F,
 *   32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G       (offsets on entry)
 *
 * A: ni x nk   B: nk x nj   E: ni x nj  (= A*B, scratch)
 * C: nj x nm   D: nm x nl   F: nj x nl  (= C*D, scratch)
 * G: ni x nl   (= E*F, output)
 *
 * Loop nest used for every product X = Y * Z  (X: p x q, Y: p x r, Z: r x q):
 *
 *   for i in [0, p)
 *       X[i][0:q] = 0                       (row of X is scratch / undefined)
 *       for k in [0, r)
 *           y = broadcast( Y[i][k] )        (ymm0)
 *           for j in [0, q)
 *               X[i][j] += y * Z[k][j]      (4-wide AVX part + scalar tail)
 *
 * Row strides:
 *   row of X : q elements   row of Y : r elements   row of Z : q elements
 */

        .text
        .globl  mm3
        .type   mm3, @function

        .macro  GEMM p, rn, q, X, Y, Z

        movq    \X, %r13                /* row pointer of X          */
        movq    \Y, %r14                /* row pointer of Y          */
        movq    \Z, %r12                /* base pointer of Z         */
        movq    \q, %r10
        andq    $-4, %r10               /* length handled by AVX     */
        xorq    %rbx, %rbx              /* i = 0                     */

1:      /* ---------- row i of X ---------- */

        /* zero the whole row of X (it has undefined contents) */
        vxorpd  %ymm2, %ymm2, %ymm2
        xorq    %rax, %rax
        cmpq    %r10, %rax
        jge     3f
2:      vmovupd %ymm2, (%r13, %rax, 8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jl      2b
3:      cmpq    \q, %rax
        jge     5f
4:      movq    $0, (%r13, %rax, 8)     /* scalar tail: store +0.0   */
        incq    %rax
        cmpq    \q, %rax
        jl      4b
5:

        xorq    %rbp, %rbp              /* k = 0                     */
        movq    %r12, %r15              /* r15 = row k of Z          */

6:      cmpq    \rn, %rbp
        jge     11f
        vbroadcastsd (%r14, %rbp, 8), %ymm0     /* ymm0 = Y[i][k]   */

        xorq    %rax, %rax
        cmpq    %r10, %rax
        jge     8f
7:      vmovupd (%r15, %rax, 8), %ymm1          /* Z[k][j:j+3]      */
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r13, %rax, 8), %ymm1, %ymm1   /* += X[i][j:j+3]   */
        vmovupd %ymm1, (%r13, %rax, 8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jl      7b

8:      cmpq    \q, %rax
        jge     10f
9:      vmovsd  (%r15, %rax, 8), %xmm1          /* scalar tail       */
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r13, %rax, 8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r13, %rax, 8)
        incq    %rax
        cmpq    \q, %rax
        jl      9b

10:     leaq    (%r15, \q, 8), %r15             /* next row of Z: stride q */
        incq    %rbp
        jmp     6b

11:     leaq    (%r13, \q, 8), %r13             /* next row of X: stride q */
        leaq    (%r14, \rn, 8), %r14            /* next row of Y: stride r */
        incq    %rbx
        cmpq    \p, %rbx
        jl      1b

        .endm

mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /*
         * Stack arguments after the six pushes:
         *   A = 56(%rsp)   B = 64(%rsp)   F = 72(%rsp)
         *   C = 80(%rsp)   D = 88(%rsp)   G = 96(%rsp)
         */

        /* E = A * B :  p = ni, r = nk, q = nj */
        GEMM    %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

        /* F = C * D :  p = nj, r = nm, q = nl */
        GEMM    %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

        /* G = E * F :  p = ni, r = nj, q = nl */
        GEMM    %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        vzeroupper
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
