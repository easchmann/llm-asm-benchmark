/*
 *  mm3:  G = (A * B) * (C * D)
 *
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D,
 *           double *G);
 *
 *  A : ni x nk      B : nk x nj      E = A*B : ni x nj   (scratch)
 *  C : nj x nm      D : nm x nl      F = C*D : nj x nl   (scratch)
 *  G = E*F : ni x nl (output only)
 *
 *  All matrices are row-major:  M(i, j) = M[i*cols + j].
 *
 *  x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
 *  Uses AVX / AVX2 only (no AVX-512, no FMA).  Calls nothing.
 *
 *  Each of the three products is evaluated as a sequence of rank-1
 *  updates   X[row] += s * Y[row],
 *  where Y is a row of the right factor, X is the matching row of the
 *  product and s is one scalar of the left factor broadcast into a ymm
 *  register.  Every such update touches exactly one full row of Y and
 *  one full row of X, so no pointer ever runs past the end of an array.
 *  The 16-wide vector loop is entered only when at least 16 elements
 *  remain (and likewise for the 8-wide loop), and the leftovers are
 *  handled with 2-wide (xmm) and scalar (movsd) steps.
 *
 *  Register use:
 *      %r12 = ni   %r13 = nj   %r14 = nk   %r15 = nl   %rbx = nm
 *      %r9  = E    (kept for the whole function)
 *      %ymm7 holds the broadcast scalar inside the DAXPY macro.
 *      Macros clobber only %r10, %r11 and %ymm0..%ymm10.
 */

        .text
        .p2align 5
        .globl  mm3
        .type   mm3, @function

/* ------------------------------------------------------------------
 *  ZEROFILL  dst, len
 *      dst[0 .. len) = 0.0
 *      clobbers: %r10, %r11, %ymm0
 * ------------------------------------------------------------------ */
        .macro  ZEROFILL dst, len
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r10, %r10                  /* i = 0                      */
        leaq    -8(\len), %r11              /* last start of an 8-wide    */
        cmpq    %r11, %r10
        jg      .Lzf_tail\@                 /* len < 8 -> scalar only     */
.Lzf_bulk\@:
        vmovupd %ymm0,    (\dst, %r10, 8)
        vmovupd %ymm0,  32(\dst, %r10, 8)
        addq    $8, %r10
        cmpq    %r11, %r10
        jle     .Lzf_bulk\@
.Lzf_tail\@:
        cmpq    \len, %r10
        jge     .Lzf_end\@
        vmovsd  %xmm0, (\dst, %r10, 8)      /* one double at a time       */
        incq    %r10
        jmp     .Lzf_tail\@
.Lzf_end\@:
        .endm

/* ------------------------------------------------------------------
 *  DAXPY  src, dst, len
 *      dst[i] += ymm7[0] * src[i],   i = 0 .. len-1
 *      %ymm7 must already hold the scalar broadcast (all 4 lanes).
 *      clobbers: %r10, %r11, %ymm0..%ymm5, %ymm9, %ymm10
 * ------------------------------------------------------------------ */
        .macro  DAXPY src, dst, len
        xorq    %r10, %r10                  /* i = 0                      */
        leaq    -16(\len), %r11
        cmpq    %r11, %r10
        jg      .Lax8\@                     /* len < 16 -> try 8-wide     */

        /* ---- 16 doubles per iteration ---- */
.Lax16\@:
        vmovupd    (\src, %r10, 8), %ymm0
        vmovupd  32(\src, %r10, 8), %ymm1
        vmovupd  64(\src, %r10, 8), %ymm2
        vmovupd  96(\src, %r10, 8), %ymm3
        vmovupd    (\dst, %r10, 8), %ymm4
        vmovupd  32(\dst, %r10, 8), %ymm5
        vmovupd  64(\dst, %r10, 8), %ymm9
        vmovupd  96(\dst, %r10, 8), %ymm10
        vmulpd  %ymm7, %ymm0, %ymm0
        vmulpd  %ymm7, %ymm1, %ymm1
        vmulpd  %ymm7, %ymm2, %ymm2
        vmulpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm4,  %ymm0, %ymm4
        vaddpd  %ymm5,  %ymm1, %ymm5
        vaddpd  %ymm9,  %ymm2, %ymm9
        vaddpd  %ymm10, %ymm3, %ymm10
        vmovupd %ymm4,    (\dst, %r10, 8)
        vmovupd %ymm5,  32(\dst, %r10, 8)
        vmovupd %ymm9,  64(\dst, %r10, 8)
        vmovupd %ymm10, 96(\dst, %r10, 8)
        addq    $16, %r10
        cmpq    %r11, %r10
        jle     .Lax16\@

        /* ---- 8 doubles per iteration ---- */
.Lax8\@:
        leaq    -8(\len), %r11
        cmpq    %r11, %r10
        jg      .Lax_pair\@                 /* len < i+8 -> try 2-wide    */
        vmovupd   (\src, %r10, 8), %ymm0
        vmovupd 32(\src, %r10, 8), %ymm1
        vmovupd   (\dst, %r10, 8), %ymm2
        vmovupd 32(\dst, %r10, 8), %ymm3
        vmulpd  %ymm7, %ymm0, %ymm0
        vmulpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm0, %ymm2
        vaddpd  %ymm3, %ymm1, %ymm3
        vmovupd %ymm2,   (\dst, %r10, 8)
        vmovupd %ymm3, 32(\dst, %r10, 8)
        addq    $8, %r10
        jmp     .Lax8\@

        /* ---- 2 doubles per iteration ---- */
.Lax_pair\@:
        leaq    2(%r10), %r11
        cmpq    \len, %r11
        jg      .Lax_one\@                  /* fewer than 2 left          */
        vmovupd   (\src, %r10, 8), %xmm0
        vmovupd   (\dst, %r10, 8), %xmm2
        vmulpd  %xmm7, %xmm0, %xmm0
        vaddpd  %xmm2, %xmm0, %xmm2
        vmovupd %xmm2, (\dst, %r10, 8)
        addq    $2, %r10
        jmp     .Lax_pair\@

        /* ---- 1 double per iteration ---- */
.Lax_one\@:
        cmpq    \len, %r10
        jge     .Lax_end\@
        vmovsd  (\src, %r10, 8), %xmm0
        vmovsd  (\dst, %r10, 8), %xmm2
        vmulsd  %xmm7, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm2
        vmovsd  %xmm2, (\dst, %r10, 8)
        incq    %r10
        jmp     .Lax_one\@
.Lax_end\@:
        .endm

/* ================================================================== */

mm3:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* stack arguments after the 5 pushes (40 bytes):
             A = 48(%rsp), B = 56(%rsp), F = 64(%rsp),
             C = 72(%rsp), D = 80(%rsp), G = 88(%rsp)                   */

        movq    %rdi, %r12                  /* ni                        */
        movq    %rsi, %r13                  /* nj                        */
        movq    %rdx, %r14                  /* nk                        */
        movq    %rcx, %r15                  /* nl                        */
        movq    %r8,  %rbx                  /* nm                        */
        /* %r9 = E on entry, kept for the whole function                 */

        /* ============================================================
         *  E = A * B        (ni x nk) * (nk x nj)  ->  E (ni x nj)
         * ============================================================ */
        movq    %r12, %rax
        imulq   %r13, %rax                  /* ni*nj elements            */
        ZEROFILL %r9, %rax                  /* zero E                    */

        movq    48(%rsp), %rdx              /* row ptr of A              */
        movq    %r9,      %rcx              /* row ptr of E              */
        xorq    %r8, %r8                    /* i = 0                     */
.L1i:
        movq    56(%rsp), %rsi              /* row ptr of B (row k)      */
        xorq    %rdi, %rdi                  /* k = 0                     */
.L1k:
        vbroadcastsd (%rdx, %rdi, 8), %ymm7 /* a = A[i][k]               */
        DAXPY   %rsi, %rcx, %r13            /* E[i][] += a * B[k][]      */
        leaq    (%rsi, %r13, 8), %rsi       /* next row of B             */
        incq    %rdi
        cmpq    %r14, %rdi                  /* k < nk                    */
        jl      .L1k
        leaq    (%rdx, %r14, 8), %rdx       /* next row of A             */
        leaq    (%rcx, %r13, 8), %rcx       /* next row of E             */
        incq    %r8
        cmpq    %r12, %r8                   /* i < ni                    */
        jl      .L1i

        /* ============================================================
         *  F = C * D        (nj x nm) * (nm x nl)  ->  F (nj x nl)
         * ============================================================ */
        movq    %r13, %rax
        imulq   %r15, %rax                  /* nj*nl elements            */
        movq    64(%rsp), %rdi              /* F                         */
        ZEROFILL %rdi, %rax                 /* zero F                    */

        movq    72(%rsp), %rdx              /* row ptr of C              */
        movq    64(%rsp), %rcx              /* row ptr of F              */
        xorq    %r8, %r8                    /* j = 0                     */
.L2j:
        movq    80(%rsp), %rsi              /* row ptr of D (row m)      */
        xorq    %rdi, %rdi                  /* m = 0                     */
.L2m:
        vbroadcastsd (%rdx, %rdi, 8), %ymm7 /* c = C[j][m]               */
        DAXPY   %rsi, %rcx, %r15            /* F[j][] += c * D[m][]      */
        leaq    (%rsi, %r15, 8), %rsi       /* next row of D             */
        incq    %rdi
        cmpq    %rbx, %rdi                  /* m < nm                    */
        jl      .L2m
        leaq    (%rdx, %rbx, 8), %rdx       /* next row of C             */
        leaq    (%rcx, %r15, 8), %rcx       /* next row of F             */
        incq    %r8
        cmpq    %r13, %r8                   /* j < nj                    */
        jl      .L2j

        /* ============================================================
         *  G = E * F        (ni x nj) * (nj x nl)  ->  G (ni x nl)
         * ============================================================ */
        movq    %r12, %rax
        imulq   %r15, %rax                  /* ni*nl elements            */
        movq    88(%rsp), %rdi              /* G                         */
        ZEROFILL %rdi, %rax                 /* zero G                    */

        movq    %r9,      %rdx              /* row ptr of E              */
        movq    88(%rsp), %rcx              /* row ptr of G              */
        xorq    %r8, %r8                    /* i = 0                     */
.L3i:
        movq    64(%rsp), %rsi              /* row ptr of F (row j)      */
        xorq    %rdi, %rdi                  /* j = 0                     */
.L3j:
        vbroadcastsd (%rdx, %rdi, 8), %ymm7 /* e = E[i][j]               */
        DAXPY   %rsi, %rcx, %r15            /* G[i][] += e * F[j][]      */
        leaq    (%rsi, %r15, 8), %rsi       /* next row of F             */
        incq    %rdi
        cmpq    %r13, %rdi                  /* j < nj                    */
        jl      .L3j
        leaq    (%rdx, %r13, 8), %rdx       /* next row of E             */
        leaq    (%rcx, %r15, 8), %rcx       /* next row of G             */
        incq    %r8
        cmpq    %r12, %r8                   /* i < ni                    */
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
