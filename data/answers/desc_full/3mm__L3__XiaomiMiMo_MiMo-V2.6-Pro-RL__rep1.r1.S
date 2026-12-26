/* -----------------------------------------------------------------
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D,
 *           double *G);
 *
 *    E(ni x nj) = A(ni x nk) * B(nk x nj)
 *    F(nj x nl) = C(nj x nm) * D(nm x nl)
 *    G(ni x nl) = E(ni x nj) * F(nj x nl)
 *    all matrices row major;  E and F are scratch.
 *
 *    System V AMD64:  rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
 *                     8(%rsp)=A   16(%rsp)=B   24(%rsp)=F
 *                     32(%rsp)=C  40(%rsp)=D   48(%rsp)=G
 * ----------------------------------------------------------------- */

        .section        .note.GNU-stack,"",@progbits
        .text

/* -----------------------------------------------------------------
 * MATMUL macro:  O(p x r) = M(p x q) * N(q x r)   (row major)
 *
 *   in :  r8 = p,  r9 = q,  r10 = r,  r11 = M,  rbx = N,  rbp = O
 *
 *   Blocking:  the rows of O are processed in panels of up to 8 rows,
 *   so the current block of columns of N is fetched from memory only
 *   once per panel.  Columns are processed 16 at a time (4 wide AVX
 *   register accumulators), then 4 at a time, then one at a time.
 *
 *   Clobbers every general purpose register except rsp and ymm0-5.
 *   mm3 keeps all of its own state on the stack.
 * ----------------------------------------------------------------- */

        .macro  MATMUL

        /* ---- setup ------------------------------------------------ */
        movq    %r10, %r12              /* r12 = soN = r*8      */
        shlq    $3,  %r12
        movq    %r9,  %r13              /* r13 = soM = q*8      */
        shlq    $3,  %r13
        movq    %r11, %r14              /* r14 = M row pointer  */
        movq    %rbp, %r15              /* r15 = O row pointer  */
        testq   %r8,  %r8               /* r8  = rows left      */
        jle     .Lmout\@

        /* ---- panel of rows ---------------------------------------- */
.Lpanel\@:
        movq    $8,  %rdi               /* rows in this panel       */
        cmpq    %r8, %rdi
        jle     .Lpset\@
        movq    %r8, %rdi
.Lpset\@:

        /* ---- 16 columns at a time --------------------------------- */
        xorq    %rbp, %rbp              /* joff = 0                 */
.Lc16\@:
        leaq    128(%rbp), %rax
        cmpq    %r12, %rax              /* 16 columns fit?          */
        ja      .Lc4\@
        movq    %rdi, %r11              /* rows left in panel       */
        movq    %r14, %rax              /* mptr                     */
        leaq    (%r15,%rbp), %rsi       /* optr                     */
.Lrow16\@:
        leaq    (%rbx,%rbp), %rcx       /* nptr                     */
        movq    %rax, %rdx
        addq    %r13, %rdx              /* end of this row of M     */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
.Lk16\@:
        vbroadcastsd (%rax),    %ymm4
        vmovupd (%rcx),         %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%rcx),       %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd 64(%rcx),       %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 96(%rcx),       %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $8, %rax
        addq    %r12, %rcx
        cmpq    %rdx, %rax
        jb      .Lk16\@
        vmovupd %ymm0,  (%rsi)
        vmovupd %ymm1, 32(%rsi)
        vmovupd %ymm2, 64(%rsi)
        vmovupd %ymm3, 96(%rsi)
        movq    %rdx, %rax              /* next row of M            */
        addq    %r12, %rsi              /* next row of O            */
        decq    %r11
        jnz     .Lrow16\@
        addq    $128, %rbp
        jmp     .Lc16\@

        /* ---- 4 columns at a time ---------------------------------- */
.Lc4\@:
        leaq    32(%rbp), %rax
        cmpq    %r12, %rax
        ja      .Lc1\@
        movq    %rdi, %r11
        movq    %r14, %rax
        leaq    (%r15,%rbp), %rsi
.Lrow4\@:
        leaq    (%rbx,%rbp), %rcx
        movq    %rax, %rdx
        addq    %r13, %rdx
        vxorpd  %ymm0, %ymm0, %ymm0
.Lk4\@:
        vbroadcastsd (%rax), %ymm4
        vmovupd (%rcx),      %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    $8, %rax
        addq    %r12, %rcx
        cmpq    %rdx, %rax
        jb      .Lk4\@
        vmovupd %ymm0, (%rsi)
        movq    %rdx, %rax
        addq    %r12, %rsi
        decq    %r11
        jnz     .Lrow4\@
        addq    $32, %rbp
        jmp     .Lc4\@

        /* ---- remaining columns, one at a time --------------------- */
.Lc1\@:
        cmpq    %r12, %rbp
        jae     .Lnextp\@
        movq    %rdi, %r11
        movq    %r14, %rax
        leaq    (%r15,%rbp), %rsi
.Lrow1\@:
        leaq    (%rbx,%rbp), %rcx
        movq    %rax, %rdx
        addq    %r13, %rdx
        vxorpd  %xmm0, %xmm0, %xmm0
.Lk1\@:
        vmovsd  (%rax), %xmm4
        vmulsd  (%rcx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %rax
        addq    %r12, %rcx
        cmpq    %rdx, %rax
        jb      .Lk1\@
        vmovsd  %xmm0, (%rsi)
        movq    %rdx, %rax
        addq    %r12, %rsi
        decq    %r11
        jnz     .Lrow1\@
        addq    $8, %rbp
        jmp     .Lc1\@

        /* ---- next panel of rows ----------------------------------- */
.Lnextp\@:
        movq    %rdi, %rax
        imulq   %r13, %rax
        addq    %rax, %r14              /* advance M                */
        movq    %rdi, %rax
        imulq   %r12, %rax
        addq    %rax, %r15              /* advance O                */
        subq    %rdi, %r8               /* rows left                */
        jg      .Lpanel\@

.Lmout\@:
        .endm

        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $56, %rsp

        movq    %rdi,  (%rsp)           /* ni                       */
        movq    %rsi,  8(%rsp)          /* nj                       */
        movq    %rdx, 16(%rsp)          /* nk                       */
        movq    %rcx, 24(%rsp)          /* nl                       */
        movq    %r8,  32(%rsp)          /* nm                       */
        movq    %r9,  40(%rsp)          /* E                        */

        /* ---- E = A * B :  (ni x nk) * (nk x nj) = ni x nj -------- */
        movq     (%rsp), %r8            /* p = ni                   */
        movq    16(%rsp), %r9           /* q = nk                   */
        movq     8(%rsp), %r10          /* r = nj                   */
        movq   112(%rsp), %r11          /* M = A                    */
        movq   120(%rsp), %rbx          /* N = B                    */
        movq    40(%rsp), %rbp          /* O = E                    */
        MATMUL

        /* ---- F = C * D :  (nj x nm) * (nm x nl) = nj x nl -------- */
        movq     8(%rsp), %r8           /* p = nj                   */
        movq    32(%rsp), %r9           /* q = nm                   */
        movq    24(%rsp), %r10          /* r = nl                   */
        movq   136(%rsp), %r11          /* M = C                    */
        movq   144(%rsp), %rbx          /* N = D                    */
        movq   128(%rsp), %rbp          /* O = F                    */
        MATMUL

        /* ---- G = E * F :  (ni x nj) * (nj x nl) = ni x nl -------- */
        movq     (%rsp), %r8            /* p = ni                   */
        movq     8(%rsp), %r9           /* q = nj                   */
        movq    24(%rsp), %r10          /* r = nl                   */
        movq    40(%rsp), %r11          /* M = E                    */
        movq   128(%rsp), %rbx          /* N = F                    */
        movq   152(%rsp), %rbp          /* O = G                    */
        MATMUL

        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3
