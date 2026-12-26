/* mm3: G = (A*B) * (C*D)
 *
 *   E(ni x nj) = A(ni x nk) * B(nk x nj)
 *   F(nj x nl) = C(nj x nm) * D(nm x nl)
 *   G(ni x nl) = E(ni x nj) * F(nj x nl)
 *
 * Each product uses the "ikj" form with the innermost loop over the
 * column index vectorized with 256-bit AVX (4 doubles per vector),
 * plus a scalar tail loop so any runtime size >= 1 works.
 *
 * AT&T syntax, GNU assembler, System V AMD64 ABI.
 * Uses only SSE2/AVX instructions. No external calls.
 */
    .text
    .globl  mm3
    .type   mm3, @function

/* ------------------------------------------------------------------
 * MMAT: Out(R x C) += X(R x K) * Y(K x C)
 *   input register contract:
 *     %r8  = R   (rows of X and Out)
 *     %r9  = K   (columns of X, rows of Y)
 *     %r15 = C   (columns of Y and Out)
 *     %r12 = X pointer (row-major, R x K)
 *     %r13 = Y pointer (row-major, K x C)
 *     %r14 = Out pointer (row-major, R x C)
 *   clobbers: rax, rcx, rdx, rsi, rdi, r10, r11, ymm0-ymm3
 *   preserves: r8, r9, r12-r15, rbx, rbp
 * ------------------------------------------------------------------ */
.macro MMAT
    /* ---- zero the output matrix (R*C doubles) ---- */
    movq    %r8, %r10
    imulq   %r15, %r10              /* total elements */
    xorl    %eax, %eax              /* idx */
    movq    %r14, %rcx              /* ptr */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r10, %rdx
    andq    $-4, %rdx               /* count rounded down to multiple of 4 */
.Lz4\@:
    cmpq    %rdx, %rax
    jae     .Lz1\@
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lz4\@
.Lz1\@:
    cmpq    %r10, %rax
    jae     .Li0\@
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lz1\@

    /* ---- ikj accumulation ---- */
.Li0\@:
    xorl    %r10d, %r10d            /* i = 0 */
.Loi\@:
    cmpq    %r8, %r10
    jae     .Lod\@
    movq    %r10, %rcx
    imulq   %r15, %rcx
    leaq    (%r14,%rcx,8), %rsi     /* rsi = Out + i*C (out row) */
    movq    %r10, %rcx
    imulq   %r9, %rcx
    leaq    (%r12,%rcx,8), %rdi     /* rdi = X + i*K (x row) */
    xorl    %r11d, %r11d            /* k = 0 */
.Lok\@:
    cmpq    %r9, %r11
    jae     .Lkd\@
    vbroadcastsd (%rdi,%r11,8), %ymm1   /* ymm1 = X[i][k] (all 4 lanes) */
    movq    %r11, %rcx
    imulq   %r15, %rcx
    leaq    (%r13,%rcx,8), %rdx     /* rdx = Y + k*C (y row) */
    xorl    %eax, %eax              /* j = 0 */
    movq    %r15, %rcx
    andq    $-4, %rcx               /* C rounded down to multiple of 4 */
.Ljv\@:                             /* vector loop: 4 columns at a time */
    cmpq    %rcx, %rax
    jae     .Ljt\@
    vmovupd (%rdx,%rax,8), %ymm2    /* Y[k][j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2     /* a * Y[k][j..j+3] */
    vaddpd  (%rsi,%rax,8), %ymm2, %ymm2 /* + Out[i][j..j+3] */
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .Ljv\@
.Ljt\@:                             /* scalar tail: remaining 0-3 columns */
    cmpq    %r15, %rax
    jae     .Lje\@
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rsi,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    jmp     .Ljt\@
.Lje\@:
    incq    %r11
    jmp     .Lok\@
.Lkd\@:
    incq    %r10
    jmp     .Loi\@
.Lod\@:
.endm

/* ------------------------------------------------------------------
 * Stack argument layout after "pushq %rbp; movq %rsp,%rbp":
 *   16(%rbp) = A    24(%rbp) = B    32(%rbp) = F
 *   40(%rbp) = C    48(%rbp) = D    56(%rbp) = G
 * Local slots:
 *  -48(%rbp) = ni  -56(%rbp) = nj  -64(%rbp) = nk
 *  -72(%rbp) = nl  -80(%rbp) = nm  -88(%rbp) = E
 * ------------------------------------------------------------------ */
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp

    movq    %rdi, -48(%rbp)         /* ni */
    movq    %rsi, -56(%rbp)         /* nj */
    movq    %rdx, -64(%rbp)         /* nk */
    movq    %rcx, -72(%rbp)         /* nl */
    movq    %r8,  -80(%rbp)         /* nm */
    movq    %r9,  -88(%rbp)         /* E  */

    /* ---- E = A * B : (ni x nk) * (nk x nj) ---- */
    movq    -48(%rbp), %r8          /* R = ni */
    movq    -64(%rbp), %r9          /* K = nk */
    movq    -56(%rbp), %r15         /* C = nj */
    movq    16(%rbp), %r12          /* X = A */
    movq    24(%rbp), %r13          /* Y = B */
    movq    -88(%rbp), %r14         /* Out = E */
    MMAT

    /* ---- F = C * D : (nj x nm) * (nm x nl) ---- */
    movq    -56(%rbp), %r8          /* R = nj */
    movq    -80(%rbp), %r9          /* K = nm */
    movq    -72(%rbp), %r15         /* C = nl */
    movq    40(%rbp), %r12          /* X = C */
    movq    48(%rbp), %r13          /* Y = D */
    movq    32(%rbp), %r14          /* Out = F */
    MMAT

    /* ---- G = E * F : (ni x nj) * (nj x nl) ---- */
    movq    -48(%rbp), %r8          /* R = ni */
    movq    -56(%rbp), %r9          /* K = nj */
    movq    -72(%rbp), %r15         /* C = nl */
    movq    -88(%rbp), %r12         /* X = E */
    movq    32(%rbp), %r13          /* Y = F */
    movq    56(%rbp), %r14          /* Out = G */
    MMAT

    vzeroupper
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
