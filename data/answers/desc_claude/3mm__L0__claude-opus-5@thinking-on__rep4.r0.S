/* mm3: three chained matrix multiplications
 *   E = A*B   (ni x nk) * (nk x nj)
 *   F = C*D   (nj x nm) * (nm x nl)
 *   G = E*F   (ni x nj) * (nj x nl)
 *
 * x86-64 System V, AVX/AVX2 (no AVX-512, no FMA used).
 */

    .text

/* ---- column panel blocking size (in doubles) ---- */
    .equ JBLK, 64

/* ---- incoming parameter slots (offsets from %rbp) ---- */
    .equ P_NI, -56
    .equ P_NJ, -64
    .equ P_NK, -72
    .equ P_NL, -80
    .equ P_NM, -88
    .equ P_E,  -96
    .equ P_A,  -104
    .equ P_B,  -112
    .equ P_F,  -120
    .equ P_C,  -128
    .equ P_D,  -136
    .equ P_G,  -144

/* ---- kernel bookkeeping slots (offsets from %rbp) ---- */
    .equ K_M,  -160         /* rows of A/C                  */
    .equ K_N,  -168         /* cols of B/C                  */
    .equ K_K,  -176         /* cols of A / rows of B        */
    .equ K_A,  -184
    .equ K_B,  -192
    .equ K_C,  -200
    .equ K_AS, -208         /* A row stride in bytes = k*8  */
    .equ K_BS, -216         /* B and C row stride   = n*8   */
    .equ K_JB, -224         /* current column panel base    */
    .equ K_JL, -232         /* current column panel length  */
    .equ K_I,  -240         /* current row index            */
    .equ K_JJ, -248         /* column offset inside panel   */
    .equ K_CL, -256         /* columns in current block     */
    .equ K_IR, -264         /* rows in current row panel    */

/* ======================================================================
 * helper macros
 * ====================================================================== */

/* zero the 8 accumulators */
    .macro ZERO8
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    .endm

/* multiply-accumulate 4 rows x 8 columns.
 * ymm8/ymm9  : B[k][jj..jj+7]
 * r8..r11    : pointers to A[i+r][k]   (clamped to valid rows)
 * rbx        : pointer to B[k][jj]
 * rsi        : B row stride in bytes
 * accumulators ymm0..ymm7, temps ymm10/ymm11
 */
    .macro MACC
    vbroadcastsd (%r8), %ymm10
    vmulpd  %ymm10, %ymm8,  %ymm11
    vaddpd  %ymm11, %ymm0,  %ymm0
    vmulpd  %ymm10, %ymm9,  %ymm11
    vaddpd  %ymm11, %ymm1,  %ymm1

    vbroadcastsd (%r9), %ymm10
    vmulpd  %ymm10, %ymm8,  %ymm11
    vaddpd  %ymm11, %ymm2,  %ymm2
    vmulpd  %ymm10, %ymm9,  %ymm11
    vaddpd  %ymm11, %ymm3,  %ymm3

    vbroadcastsd (%r10), %ymm10
    vmulpd  %ymm10, %ymm8,  %ymm11
    vaddpd  %ymm11, %ymm4,  %ymm4
    vmulpd  %ymm10, %ymm9,  %ymm11
    vaddpd  %ymm11, %ymm5,  %ymm5

    vbroadcastsd (%r11), %ymm10
    vmulpd  %ymm10, %ymm8,  %ymm11
    vaddpd  %ymm11, %ymm6,  %ymm6
    vmulpd  %ymm10, %ymm9,  %ymm11
    vaddpd  %ymm11, %ymm7,  %ymm7

    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    addq    %rsi, %rbx
    .endm

/* ======================================================================
 * GEMM macro:  C = A * B
 *   \mo  : memory operand holding m   (rows of A and C)
 *   \no  : memory operand holding n   (cols of B and C)
 *   \ko  : memory operand holding k   (cols of A, rows of B)
 *   \Ao  : memory operand holding pointer A
 *   \Bo  : memory operand holding pointer B
 *   \Co  : memory operand holding pointer C
 * All matrices row-major, leading dimension == number of columns.
 * C is fully overwritten (no need to pre-zero it).
 * ====================================================================== */
    .macro GEMM mo, no, ko, Ao, Bo, Co
    movq    \mo, %rax
    movq    %rax, K_M(%rbp)
    movq    \no, %rax
    movq    %rax, K_N(%rbp)
    shlq    $3, %rax
    movq    %rax, K_BS(%rbp)
    movq    \ko, %rax
    movq    %rax, K_K(%rbp)
    shlq    $3, %rax
    movq    %rax, K_AS(%rbp)
    movq    \Ao, %rax
    movq    %rax, K_A(%rbp)
    movq    \Bo, %rax
    movq    %rax, K_B(%rbp)
    movq    \Co, %rax
    movq    %rax, K_C(%rbp)

    movq    $0, K_JB(%rbp)

/* ---------------- column panel loop ---------------- */
.Ljb\@:
    movq    K_N(%rbp), %rax
    subq    K_JB(%rbp), %rax        /* n - jb                      */
    movq    $JBLK, %rdx
    cmpq    %rdx, %rax
    cmovg   %rdx, %rax              /* jlen = min(JBLK, n-jb)      */
    movq    %rax, K_JL(%rbp)

    movq    $0, K_I(%rbp)

/* ---------------- row panel loop (4 rows) ---------------- */
.Li\@:
    movq    K_M(%rbp), %rax
    subq    K_I(%rbp), %rax
    movq    $4, %rdx
    cmpq    %rdx, %rax
    cmovg   %rdx, %rax              /* rr = min(4, m-i)            */
    movq    %rax, K_IR(%rbp)

    movq    $0, K_JJ(%rbp)

/* ---------------- column block loop (8 cols) ---------------- */
.Ljj\@:
    movq    K_JL(%rbp), %rax
    subq    K_JJ(%rbp), %rax
    movq    $8, %rdx
    cmpq    %rdx, %rax
    cmovg   %rdx, %rax              /* cols = min(8, jlen-jj)      */
    movq    %rax, K_CL(%rbp)

    /* ---- A row pointers, clamped to the last valid row ---- */
    movq    K_I(%rbp), %rax
    imulq   K_AS(%rbp), %rax
    addq    K_A(%rbp), %rax
    movq    %rax, %r8               /* a0 = A + i*astride          */

    movq    K_AS(%rbp), %rdx
    movq    K_IR(%rbp), %rcx        /* rr                          */

    xorl    %esi, %esi
    cmpq    $1, %rcx
    cmovg   %rdx, %rsi
    leaq    (%r8,%rsi), %r9         /* a1                          */
    xorl    %esi, %esi
    cmpq    $2, %rcx
    cmovg   %rdx, %rsi
    leaq    (%r9,%rsi), %r10        /* a2                          */
    xorl    %esi, %esi
    cmpq    $3, %rcx
    cmovg   %rdx, %rsi
    leaq    (%r10,%rsi), %r11       /* a3                          */

    /* ---- C row pointers, clamped the same way ---- */
    movq    K_JB(%rbp), %rdi
    addq    K_JJ(%rbp), %rdi        /* absolute column index       */

    movq    K_I(%rbp), %rax
    imulq   K_BS(%rbp), %rax
    addq    K_C(%rbp), %rax
    leaq    (%rax,%rdi,8), %rax
    movq    %rax, %r12              /* c0                          */

    movq    K_BS(%rbp), %rdx
    xorl    %esi, %esi
    cmpq    $1, %rcx
    cmovg   %rdx, %rsi
    leaq    (%r12,%rsi), %r13       /* c1                          */
    xorl    %esi, %esi
    cmpq    $2, %rcx
    cmovg   %rdx, %rsi
    leaq    (%r13,%rsi), %r14       /* c2                          */
    xorl    %esi, %esi
    cmpq    $3, %rcx
    cmovg   %rdx, %rsi
    leaq    (%r14,%rsi), %r15       /* c3                          */

    /* ---- B pointer and loop counters ---- */
    movq    K_B(%rbp), %rax
    leaq    (%rax,%rdi,8), %rbx     /* b = B + jcol*8              */
    movq    K_BS(%rbp), %rsi        /* B row stride                */
    movq    K_K(%rbp), %rcx         /* k iterations (>= 1)         */

    cmpq    $8, K_CL(%rbp)
    jne     .Lmask\@

/* ---------- full 4x8 block ---------- */
    ZERO8
.Lkf\@:
    vmovupd (%rbx), %ymm8
    vmovupd 32(%rbx), %ymm9
    MACC
    decq    %rcx
    jnz     .Lkf\@

    vmovupd %ymm0, (%r12)
    vmovupd %ymm1, 32(%r12)
    vmovupd %ymm2, (%r13)
    vmovupd %ymm3, 32(%r13)
    vmovupd %ymm4, (%r14)
    vmovupd %ymm5, 32(%r14)
    vmovupd %ymm6, (%r15)
    vmovupd %ymm7, 32(%r15)
    jmp     .Ljjnext\@

/* ---------- partial block (1..7 columns), masked ---------- */
.Lmask\@:
    movq    $8, %rax
    subq    K_CL(%rbp), %rax        /* 8 - cols  (0..7)            */
    leaq    mm3_masktab(%rip), %rdx
    leaq    (%rdx,%rax,8), %rdx
    vmovupd (%rdx), %ymm12          /* mask for lanes 0..3         */
    vmovupd 32(%rdx), %ymm13        /* mask for lanes 4..7         */

    ZERO8
.Lkm\@:
    vmaskmovpd (%rbx), %ymm12, %ymm8
    vmaskmovpd 32(%rbx), %ymm13, %ymm9
    MACC
    decq    %rcx
    jnz     .Lkm\@

    vmaskmovpd %ymm0, %ymm12, (%r12)
    vmaskmovpd %ymm1, %ymm13, 32(%r12)
    vmaskmovpd %ymm2, %ymm12, (%r13)
    vmaskmovpd %ymm3, %ymm13, 32(%r13)
    vmaskmovpd %ymm4, %ymm12, (%r14)
    vmaskmovpd %ymm5, %ymm13, 32(%r14)
    vmaskmovpd %ymm6, %ymm12, (%r15)
    vmaskmovpd %ymm7, %ymm13, 32(%r15)

/* ---------------- loop advance ---------------- */
.Ljjnext\@:
    movq    K_CL(%rbp), %rax
    addq    %rax, K_JJ(%rbp)
    movq    K_JJ(%rbp), %rax
    cmpq    K_JL(%rbp), %rax
    jl      .Ljj\@

    addq    $4, K_I(%rbp)
    movq    K_I(%rbp), %rax
    cmpq    K_M(%rbp), %rax
    jl      .Li\@

    addq    $JBLK, K_JB(%rbp)
    movq    K_JB(%rbp), %rax
    cmpq    K_N(%rbp), %rax
    jl      .Ljb\@
    .endm

/* ======================================================================
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 * ====================================================================== */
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
    subq    $248, %rsp

    /* register arguments */
    movq    %rdi, P_NI(%rbp)
    movq    %rsi, P_NJ(%rbp)
    movq    %rdx, P_NK(%rbp)
    movq    %rcx, P_NL(%rbp)
    movq    %r8,  P_NM(%rbp)
    movq    %r9,  P_E(%rbp)

    /* stack arguments: A, B, F, C, D, G */
    movq    16(%rbp), %rax
    movq    %rax, P_A(%rbp)
    movq    24(%rbp), %rax
    movq    %rax, P_B(%rbp)
    movq    32(%rbp), %rax
    movq    %rax, P_F(%rbp)
    movq    40(%rbp), %rax
    movq    %rax, P_C(%rbp)
    movq    48(%rbp), %rax
    movq    %rax, P_D(%rbp)
    movq    56(%rbp), %rax
    movq    %rax, P_G(%rbp)

    /* E = A * B :  (ni x nk) * (nk x nj) -> ni x nj */
    GEMM    P_NI(%rbp), P_NJ(%rbp), P_NK(%rbp), P_A(%rbp), P_B(%rbp), P_E(%rbp)

    /* F = C * D :  (nj x nm) * (nm x nl) -> nj x nl */
    GEMM    P_NJ(%rbp), P_NL(%rbp), P_NM(%rbp), P_C(%rbp), P_D(%rbp), P_F(%rbp)

    /* G = E * F :  (ni x nj) * (nj x nl) -> ni x nl */
    GEMM    P_NI(%rbp), P_NL(%rbp), P_NJ(%rbp), P_E(%rbp), P_F(%rbp), P_G(%rbp)

    vzeroupper
    addq    $248, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm3, .-mm3

/* ----------------------------------------------------------------------
 * mask table: loading 4 qwords starting at index (8-c) yields a mask
 * whose lane l is set iff l < c; starting at (8-c)+4 gives lanes 4..7.
 * ---------------------------------------------------------------------- */
    .section .rodata
    .align  32
mm3_masktab:
    .quad   -1, -1, -1, -1, -1, -1, -1, -1
    .quad   0, 0, 0, 0, 0, 0, 0, 0

    .section .note.GNU-stack,"",@progbits
