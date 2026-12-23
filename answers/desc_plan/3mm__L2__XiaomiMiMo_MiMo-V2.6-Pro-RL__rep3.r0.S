/*
 * mm3.S — x86-64 (System V AMD64, GNU assembler, AT&T syntax)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 *   A : ni x nk   B : nk x nj   ->  E = A*B    : ni x nj   (scratch)
 *   C : nj x nm   D : nm x nl   ->  F = C*D    : nj x nl   (scratch)
 *   E : ni x nj   F : nj x nl   ->  G = E*F    : ni x nl   (output)
 *
 * All matrices are row major: element (p,q) of a matrix with c columns
 * lives at index p*c + q.  G is written completely (each output row is
 * zeroed before it is accumulated), so its incoming contents do not
 * matter.  E and F are used as scratch space.  Nothing else is called.
 *
 * Only SSE2 / AVX / AVX2-class instructions are used (no AVX-512).
 */

        .text

/*
 * Generic kernel, expanded three times (once per phase):
 *
 *   O = X * Y
 *   O : \nocc rows x \ncol cols
 *   X : \nocc rows x \ninn cols
 *   Y : \ninn rows x \ncol cols
 *
 * \Ob / \Xb / \Yb : operands that yield the base pointers (all three are
 * memory operands holding a pointer, e.g. 16(%rbp) or -48(%rbp)).
 *
 *   O[i][j] = sum_t X[i][t] * Y[t][j]
 *
 * The whole output row is zeroed first, then every inner index t
 * contributes  X[i][t] * (row t of Y)  to it.  The contiguous column
 * index is vectorised 4 doubles at a time (AVX, \nvec = ncol & ~3);
 * the remaining 0..3 elements use scalar doubles.
 *
 * Working registers (identical in all three expansions):
 *   %rdi  i counter          %rax  OROW        %rsi  XP (row of X)
 *   %rcx  XEND               %rdx  YP (row of Y)   %r8  OEND
 *   %r9   OVEC               %r10  VP (or nvec)    %r11  BP
 *   %ymm0 broadcast X[i][t]  %ymm1 output chunk    %ymm2 operand chunk
 *   %ymm3 zero
 * The size registers are never touched by the kernel.
 */
        .macro  KERNEL nocc, ncol, ninn, Ob, Xb, Yb

        xorq    %rdi, %rdi              /* i = 0                      */
        movq    \Ob, %rax               /* OROW                       */
        movq    \Xb, %rsi               /* XP  = X + 8*i*ninn         */

1:                                      /* ------------- rows -------- */
        movq    \Yb, %rdx               /* YP = Y base (each row)     */
        movq    \ncol, %r10
        andq    $-4, %r10               /* nvec = ncol & ~3           */
        leaq    (%rax,%r10,8), %r9      /* OVEC = OROW + 8*nvec       */
        leaq    (%rax,\ncol,8), %r8     /* OEND = OROW + 8*ncol       */

        /* ----- zero the output row [OROW, OEND) ----- */
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rax, %r10              /* VP = OROW                  */
2:
        cmpq    %r9, %r10
        jae     3f
        vmovupd %ymm3, (%r10)           /* 4 doubles                  */
        addq    $32, %r10
        jmp     2b
3:
        cmpq    %r8, %r10
        jae     4f
        vmovsd  %xmm3, (%r10)           /* 1 double (tail of the row) */
        addq    $8, %r10
        jmp     3b
4:
        /* ----- accumulate over the inner index t ----- */
        leaq    (%rsi,\ninn,8), %rcx    /* XEND = XP + 8*ninn         */
5:
        cmpq    %rcx, %rsi
        jae     8f
        vbroadcastsd (%rsi), %ymm0      /* X[i][t] -> all 4 lanes     */
        movq    %rax, %r10              /* VP = OROW                  */
        movq    %rdx, %r11              /* BP = YP                    */
6:                                      /* vector part: 4 doubles     */
        cmpq    %r9, %r10
        jae     7f
        vmovupd (%r10), %ymm1
        vmovupd (%r11), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%r10)
        addq    $32, %r10
        addq    $32, %r11
        jmp     6b
7:                                      /* scalar tail: 0..3 doubles  */
        cmpq    %r8, %r10
        jae     8f
        vmovsd  (%r10), %xmm1
        vmulsd  (%r11), %xmm0, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%r10)
        addq    $8, %r10
        addq    $8, %r11
        jmp     7b
8:                                      /* next inner index t         */
        addq    $8, %rsi                /* XP += 8                    */
        leaq    (%rdx,\ncol,8), %rdx    /* YP += 8*ncol               */
        jmp     5b

        leaq    (%rax,\ncol,8), %rax    /* OROW += 8*ncol             */
        addq    $1, %rdi                /* (XP already points at the  */
        cmpq    \nocc, %rdi             /*  next row of X)            */
        jb      1b

        .endm


        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* rsp = rbp-48, spill slot   */

        /* stack arguments (after the frame is built):
         *   A = 16(%rbp)  B = 24(%rbp)  F = 32(%rbp)
         *   C = 40(%rbp)  D = 48(%rbp)  G = 56(%rbp)
         */
        movq    %r9, -48(%rbp)          /* E (needed again in phase 3)*/
        movq    %rdi, %r12              /* ni */
        movq    %rsi, %r13              /* nj */
        movq    %rdx, %r14              /* nk */
        movq    %rcx, %r15              /* nl */
        movq    %r8,  %rbx              /* nm */

        /* --------- phase 1 : E = A * B --------------------------
           E[i][j] = sum_k A[i][k] * B[k][j]
           rows i = 0..ni-1, cols j = 0..nj-1, inner k = 0..nk-1     */
        KERNEL  %r12, %r13, %r14, -48(%rbp), 16(%rbp), 24(%rbp)

        /* --------- phase 2 : F = C * D --------------------------
           F[p][l] = sum_m C[p][m] * D[m][l]
           rows p = 0..nj-1, cols l = 0..nl-1, inner m = 0..nm-1     */
        KERNEL  %r13, %r15, %rbx, 32(%rbp), 40(%rbp), 48(%rbp)

        /* --------- phase 3 : G = E * F --------------------------
           G[i][l] = sum_t E[i][t] * F[t][l]
           rows i = 0..ni-1, cols l = 0..nl-1, inner t = 0..nj-1     */
        KERNEL  %r12, %r15, %r13, 56(%rbp), -48(%rbp), 32(%rbp)

        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
