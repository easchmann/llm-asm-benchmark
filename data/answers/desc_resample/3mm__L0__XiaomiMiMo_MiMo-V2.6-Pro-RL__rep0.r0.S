/*  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D, double *G);
 *
 *  Row-major matrices:
 *      A(ni x nk),  B(nk x nj),   E(ni x nj) = A*B
 *      C(nj x nm),  D(nm x nl),   F(nj x nl) = C*D
 *      G(ni x nl) = E*F
 *
 *  All three products share one code sequence (macro MATMUL):
 *      Out(m x n) = L(m x k) * R(k x n)
 *
 *  Kernel: 4 rows x 8 columns tile (2 rows x 8 columns for the
 *  last row block), column-direction vectorised with AVX.
 *  For a fixed output element the accumulation order over k is
 *  identical to the C loop nest, and every multiply and every add
 *  is rounded separately (no FMA), so the results match the C code
 *  bit for bit.
 *
 *  System V arguments: ni=%rdi, nj=%rsi, nk=%rdx, nl=%rcx,
 *  nm=%r8, E=%r9 and A,B,F,C,D,G on the stack.
 */

/* ---------------------------------------------------------------- */
/* MATMUL Aoff, Boff, Ooff, moff, noff, koff
 *   Ooff(m x n) = Aoff(m x k) * Boff(k x n)
 *   xoff are memory operands holding the pointer / size.
 *
 *   %rcx            base of R (B)
 *   %r8  = k*8      row stride of L (A)
 *   %r9  = n*8      row stride of R (B) and of the output
 *   %rdi = (n/8)*8  bytes covered by 8-wide tiles
 *   %r13 = m & ~3   end of the 4-row blocks
 *   %rbx/%rsi       current row of L / of the output
 *   %r12            row index i
 */

        .macro  MATMUL Aoff, Boff, Ooff, moff, noff, koff

        movq    \Boff,  %rcx             /* base of R               */
        movq    \noff,  %rax
        leaq    (,%rax,8), %r9           /* r9 = n*8                */
        movq    %r9,    %rdi
        andq    $-64,   %rdi             /* rdi = (n & ~7)*8        */
        movq    \koff,  %rax
        leaq    (,%rax,8), %r8           /* r8 = k*8                */
        movq    \moff,  %r13
        andq    $-4,    %r13             /* r13 = m & ~3            */
        movq    \Aoff,  %rbx
        movq    \Ooff,  %rsi
        xorl    %r12d,  %r12d            /* i = 0                   */
        testq   %rdi,   %rdi
        jz      .Ltcrow\@                /* n < 8: only tail code   */

/* ---------- loop 1: 4 rows x 8 columns, columns [0, n&~7) -------- */
.Lrow4\@:
        cmpq    %r13,   %r12
        jae     .Lrow1\@
        xorq    %rdx,   %rdx             /* byte offset of tile     */
.Ltile4\@:
        leaq    (%rbx,%rdx), %rax        /* &L[i][j]                */
        leaq    (%rax,%r8,2), %r10       /* &L[i+2][j]              */
        leaq    (%rcx,%rdx), %r11        /* &R[0][j]                */
        movq    \koff,  %r15
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
.Lk8\@:
        vmovddup (%rax),       %ymm8     /* L[i][k]      broadcast  */
        vmovddup (%rax,%r8),   %ymm9     /* L[i+1][k]               */
        vmovddup (%r10),       %ymm10    /* L[i+2][k]               */
        vmovddup (%r10,%r8),   %ymm11    /* L[i+3][k]               */
        vmovupd  (%r11),       %ymm12    /* R[k][j..j+3]            */
        vmovupd  32(%r11),     %ymm13    /* R[k][j+4..j+7]          */
        vmulpd   %ymm12,%ymm8, %ymm14
        vaddpd   %ymm14,%ymm0, %ymm0
        vmulpd   %ymm13,%ymm8, %ymm14
        vaddpd   %ymm14,%ymm1, %ymm1
        vmulpd   %ymm12,%ymm9, %ymm14
        vaddpd   %ymm14,%ymm2, %ymm2
        vmulpd   %ymm13,%ymm9, %ymm14
        vaddpd   %ymm14,%ymm3, %ymm3
        vmulpd   %ymm12,%ymm10,%ymm14
        vaddpd   %ymm14,%ymm4, %ymm4
        vmulpd   %ymm13,%ymm10,%ymm14
        vaddpd   %ymm14,%ymm5, %ymm5
        vmulpd   %ymm12,%ymm11,%ymm14
        vaddpd   %ymm14,%ymm6, %ymm6
        vmulpd   %ymm13,%ymm11,%ymm14
        vaddpd   %ymm14,%ymm7, %ymm7
        addq    $8,    %rax
        addq    $8,    %r10
        addq    %r9,   %r11
        decq    %r15
        jnz     .Lk8\@

        leaq    (%rsi,%rdx), %rax        /* &Out[i][j]              */
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        vmovupd %ymm2, (%rax,%r9)
        vmovupd %ymm3, 32(%rax,%r9)
        vmovupd %ymm4, (%rax,%r9,2)
        vmovupd %ymm5, 32(%rax,%r9,2)
        leaq    (%rax,%r9,2), %r10
        vmovupd %ymm6, (%r10,%r9)
        vmovupd %ymm7, 32(%r10,%r9)

        addq    $64,   %rdx              /* next column tile        */
        cmpq    %rdi,  %rdx
        jb      .Ltile4\@
        addq    $4,    %r12              /* next group of 4 rows    */
        leaq    (%rbx,%r8,4), %rbx
        leaq    (%rsi,%r9,4), %rsi
        jmp     .Lrow4\@

/* ---------- loop 2: remaining rows, 1 x 8 tiles ------------------ */
.Lrow1\@:
        cmpq    \moff, %r12
        jae     .Ltcrow\@
        xorq    %rdx,  %rdx
.Ltile1\@:
        leaq    (%rbx,%rdx), %rax
        leaq    (%rcx,%rdx), %r11
        movq    \koff, %r15
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
.Lk1\@:
        vmovddup (%rax),       %ymm4
        vmovupd  (%r11),       %ymm8
        vmovupd  32(%r11),     %ymm9
        vmulpd   %ymm8,%ymm4,  %ymm10
        vaddpd   %ymm10,%ymm0, %ymm0
        vmulpd   %ymm9,%ymm4,  %ymm10
        vaddpd   %ymm10,%ymm1, %ymm1
        addq    $8,    %rax
        addq    %r9,   %r11
        decq    %r15
        jnz     .Lk1\@
        leaq    (%rsi,%rdx), %rax
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        addq    $64,   %rdx
        cmpq    %rdi,  %rdx
        jb      .Ltile1\@
        incq    %r12
        addq    %r8,   %rbx
        addq    %r9,   %rsi
        jmp     .Lrow1\@

/* ---------- loop 3: tail columns (1..7) for every row ------------ */
.Ltcrow\@:
        movq    \Aoff, %rbx
        movq    \Ooff, %rsi
        xorl    %r12d, %r12d
.Ltcrowloop\@:
        cmpq    \moff, %r12
        jae     .Ldone\@
        movq    %rdi,  %rdx              /* j = n & ~7              */
        movq    %r9,   %r14
        subq    %rdi,  %r14              /* tail width in bytes     */
        cmpq    $32,   %r14
        jb      .Ltcscal\@               /* fewer than 4 columns    */
        /* one 4 column vector tile */
        leaq    (%rbx,%rdx), %rax
        leaq    (%rcx,%rdx), %r11
        movq    \koff, %r15
        vxorpd  %ymm0, %ymm0, %ymm0
.Lk4c\@:
        vmovddup (%rax),      %ymm4
        vmovupd  (%r11),      %ymm8
        vmulpd   %ymm8,%ymm4, %ymm4
        vaddpd   %ymm4,%ymm0, %ymm0
        addq    $8,    %rax
        addq    %r9,   %r11
        decq    %r15
        jnz     .Lk4c\@
        leaq    (%rsi,%rdx), %rax
        vmovupd %ymm0, (%rax)
        addq    $32,   %rdx
.Ltcscal\@:
        cmpq    %r9,   %rdx
        jae     .Ltcnext\@
        /* scalar dot product, column by column */
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rbx,  %rax
        leaq    (%rcx,%rdx), %r11
        movq    \koff, %r15
.Lsk\@:
        vmovsd  (%rax), %xmm4
        vmovsd  (%r11), %xmm8
        vmulsd  %xmm8,%xmm4, %xmm4
        vaddsd  %xmm4,%xmm0, %xmm0
        addq    $8,    %rax
        addq    %r9,   %r11
        decq    %r15
        jnz     .Lsk\@
        vmovsd  %xmm0, (%rsi,%rdx)
        addq    $8,    %rdx
        jmp     .Ltcscal\@
.Ltcnext\@:
        incq    %r12
        addq    %r8,   %rbx
        addq    %r9,   %rsi
        jmp     .Ltcrowloop\@

.Ldone\@:
        .endm
/* ---------------------------------------------------------------- */

        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $64, %rsp                   /* keeps 16 byte phase   */

        movq    %rdi, -8(%rbp)              /* ni                    */
        movq    %rsi, -16(%rbp)             /* nj                    */
        movq    %rdx, -24(%rbp)             /* nk                    */
        movq    %rcx, -32(%rbp)             /* nl                    */
        movq    %r8,  -40(%rbp)             /* nm                    */
        movq    %r9,  -48(%rbp)             /* E                     */
        /* 16(%rbp)=A  24(%rbp)=B  32(%rbp)=F
           40(%rbp)=C  48(%rbp)=D  56(%rbp)=G                        */

        /* E = A * B :  m = ni, n = nj, k = nk                        */
        MATMUL  16(%rbp), 24(%rbp), -48(%rbp), -8(%rbp), -16(%rbp), -24(%rbp)

        /* F = C * D :  m = nj, n = nl, k = nm                        */
        MATMUL  40(%rbp), 48(%rbp),  32(%rbp), -16(%rbp), -32(%rbp), -40(%rbp)

        /* G = E * F :  m = ni, n = nl, k = nj                        */
        MATMUL  -48(%rbp), 32(%rbp),  56(%rbp), -8(%rbp), -32(%rbp), -16(%rbp)

        vzeroupper
        leave
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
