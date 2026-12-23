/*
 *  mm3:  G = (A * B) * (C * D)
 *
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D,
 *           double *G);
 *
 *  A : ni x nk      B : nk x nj      E : ni x nj   (scratch, = A*B)
 *  C : nj x nm      D : nm x nl      F : nj x nl   (scratch, = C*D)
 *  G : ni x nl      (output = E * F)
 *
 *  All matrices are row-major:  M(i,j) is at M[i*cols + j].
 *
 *  x86-64 Linux, System V ABI, GNU assembler (AT&T).
 *  Uses AVX/AVX2 only (no AVX-512).  Calls nothing.
 *
 *  Bug fixed with respect to the previous version: the vector body of
 *  the zero-fill / axpy kernels was a "do-while" loop, i.e. it always
 *  stored 8 doubles at least once.  That scribbled past the end of
 *  E / F / G (and produced wrong data) whenever a row length was < 8.
 *  Both kernels now test the length *before* entering the 8-wide loop.
 */

        .text
        .globl  mm3
        .type   mm3, @function

/* ------------------------------------------------------------------
 * ZEROFILL <dst-reg>, <len-reg>
 *      dst[0 .. len) = 0.0
 *      clobbers: %r10, %r11, %ymm0
 * ------------------------------------------------------------------ */
        .macro  ZEROFILL dst, len
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r10, %r10                  /* i = 0                     */
        leaq    -8(\len), %r11              /* last i for an 8-wide store*/
        cmpq    %r11, %r10
        jg      .Lzf_tail\@                 /* len < 8 -> scalar only    */
.Lzf_bulk\@:
        vmovupd %ymm0,   (\dst,%r10,8)
        vmovupd %ymm0, 32(\dst,%r10,8)
        addq    $8, %r10
        cmpq    %r11, %r10
        jle     .Lzf_bulk\@
.Lzf_tail\@:
        cmpq    \len, %r10
        jge     .Lzf_end\@
        vmovsd  %xmm0, (\dst,%r10,8)        /* 8-byte tail stores only   */
        incq    %r10
        jmp     .Lzf_tail\@
.Lzf_end\@:
        .endm

/* ------------------------------------------------------------------
 * DAXPY <src-reg>, <dst-reg>, <len-reg>
 *      dst[i] += ymm7[0] * src[i]      (i = 0 .. len-1)
 *      %ymm7 must already hold the scalar broadcast.
 *      clobbers: %r10, %r11, %ymm0..%ymm3
 * ------------------------------------------------------------------ */
        .macro  DAXPY src, dst, len
        leaq    -8(\len), %r11
        xorq    %r10, %r10
        cmpq    %r11, %r10
        jg      .Lax_pair\@                 /* len < 8 -> skip 8-wide    */
.Lax_bulk\@:
        vmovupd (\src,%r10,8),   %ymm0
        vmovupd 32(\src,%r10,8), %ymm1
        vmovupd (\dst,%r10,8),   %ymm2
        vmovupd 32(\dst,%r10,8), %ymm3
        vmulpd  %ymm7, %ymm0, %ymm0
        vmulpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm0, %ymm2
        vaddpd  %ymm3, %ymm1, %ymm3
        vmovupd %ymm2,   (\dst,%r10,8)
        vmovupd %ymm3, 32(\dst,%r10,8)
        addq    $8, %r10
        cmpq    %r11, %r10
        jle     .Lax_bulk\@
.Lax_pair\@:
        leaq    2(%r10), %r11
        cmpq    \len, %r11
        jg      .Lax_one\@                  /* fewer than 2 left         */
        vmovupd (%src,%r10,8), %xmm0
        vmovupd (%dst,%r10,8), %xmm2
        vmulpd  %xmm7, %xmm0, %xmm0
        vaddpd  %xmm2, %xmm0, %xmm2
        vmovupd %xmm2, (%dst,%r10,8)
        addq    $2, %r10
        jmp     .Lax_pair\@
.Lax_one\@:
        cmpq    \len, %r10
        jge     .Lax_end\@
        vmovsd  (%src,%r10,8), %xmm0
        vmovsd  (%dst,%r10,8), %xmm2
        vmulsd  %xmm7, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm2
        vmovsd  %xmm2, (%dst,%r10,8)
        incq    %r10
        jmp     .Lax_one\@
.Lax_end\@:
        .endm

/* ------------------------------------------------------------------ */

mm3:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* stack arguments after the 5 pushes (40 bytes):
             A = 48(%rsp), B = 56(%rsp), F = 64(%rsp),
             C = 72(%rsp), D = 80(%rsp), G = 88(%rsp)                */

        movq    %rdi, %r12                  /* ni                      */
        movq    %rsi, %r13                  /* nj                      */
        movq    %rdx, %r14                  /* nk                      */
        movq    %rcx, %r15                  /* nl                      */
        movq    %r8,  %rbx                  /* nm                      */
        /* %r9 = E on entry, kept for the whole function               */

        /* ==========================================================
         *  E = A * B          (ni x nk) * (nk x nj)   ->  E (ni x nj)
         * ========================================================== */
        movq    %r12, %rax
        imulq   %r13, %rax                  /* ni*nj                   */
        ZEROFILL %r9, %rax                  /* zero E                  */

        movq    48(%rsp), %rdx              /* A row pointer           */
        movq    %r9,      %rcx              /* E row pointer           */
        xorq    %r8, %r8                    /* i = 0                   */
.L1i:
        movq    56(%rsp), %rsi              /* B row pointer           */
        xorq    %rdi, %rdi                  /* k = 0                   */
.L1k:
        vbroadcastsd (%rdx,%rdi,8), %ymm7   /* a = A[i][k]             */
        DAXPY   %rsi, %rcx, %r13            /* E row += a * B row k    */
        leaq    (%rsi,%r13,8), %rsi         /* next B row              */
        incq    %rdi
        cmpq    %r14, %rdi                  /* k < nk                  */
        jl      .L1k
        leaq    (%rdx,%r14,8), %rdx         /* next A row              */
        leaq    (%rcx,%r13,8), %rcx         /* next E row              */
        incq    %r8
        cmpq    %r12, %r8                   /* i < ni                  */
        jl      .L1i

        /* ==========================================================
         *  F = C * D          (nj x nm) * (nm x nl)   ->  F (nj x nl)
         * ========================================================== */
        movq    %r13, %rax
        imulq   %r15, %rax                  /* nj*nl                   */
        movq    64(%rsp), %rdi              /* F                       */
        ZEROFILL %rdi, %rax                 /* zero F                  */

        movq    72(%rsp), %rdx              /* C row pointer           */
        movq    64(%rsp), %rcx              /* F row pointer           */
        xorq    %r8, %r8                    /* j = 0                   */
.L2j:
        movq    80(%rsp), %rsi              /* D row pointer           */
        xorq    %rdi, %rdi                  /* m = 0                   */
.L2m:
        vbroadcastsd (%rdx,%rdi,8), %ymm7   /* c = C[j][m]             */
        DAXPY   %rsi, %rcx, %r15            /* F row += c * D row m    */
        leaq    (%rsi,%r15,8), %rsi         /* next D row              */
        incq    %rdi
        cmpq    %rbx, %rdi                  /* m < nm                  */
        jl      .L2m
        leaq    (%rdx,%rbx,8), %rdx         /* next C row              */
        leaq    (%rcx,%r15,8), %rcx         /* next F row              */
        incq    %r8
        cmpq    %r13, %r8                   /* j < nj                  */
        jl      .L2j

        /* ==========================================================
         *  G = E * F          (ni x nj) * (nj x nl)   ->  G (ni x nl)
         * ========================================================== */
        movq    %r12, %rax
        imulq   %r15, %rax                  /* ni*nl                   */
        movq    88(%rsp), %rdi              /* G                       */
        ZEROFILL %rdi, %rax                 /* zero G                  */

        movq    %r9,      %rdx              /* E row pointer           */
        movq    88(%rsp), %rcx              /* G row pointer           */
        xorq    %r8, %r8                    /* i = 0                   */
.L3i:
        movq    64(%rsp), %rsi              /* F row pointer           */
        xorq    %rdi, %rdi                  /* j = 0                   */
.L3j:
        vbroadcastsd (%rdx,%rdi,8), %ymm7   /* e = E[i][j]             */
        DAXPY   %rsi, %rcx, %r15            /* G row += e * F row j    */
        leaq    (%rsi,%r15,8), %rsi         /* next F row              */
        incq    %rdi
        cmpq    %r13, %rdi                  /* j < nj                  */
        jl      .L3j
        leaq    (%rdx,%r13,8), %rdx         /* next E row              */
        leaq    (%rcx,%r15,8), %rcx         /* next G row              */
        incq    %r8
        cmpq    %r12, %r8                   /* i < ni                  */
        jl      .L3i

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
