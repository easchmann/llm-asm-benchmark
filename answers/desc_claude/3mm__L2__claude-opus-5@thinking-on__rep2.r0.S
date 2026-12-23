/* call-id: 361992 */
/* G = (A*B) * (C*D)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B, double *F,
 *          const double *C, const double *D, double *G)
 *
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * Argument locations (System V AMD64):
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 *   16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F,
 *   40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

        .text

/* ------------------------------------------------------------------ */
/* frame layout (offsets from %rbp)                                   */
/* ------------------------------------------------------------------ */
        .equ    LM,     -64             /* rows of current product    */
        .equ    LN,     -72             /* cols of current product    */
        .equ    LK,     -80             /* inner dimension            */
        .equ    LA,     -88             /* left  matrix base (M x K)  */
        .equ    LB,     -96             /* right matrix base (K x N)  */
        .equ    LC,     -104            /* dest  matrix base (M x N)  */
        .equ    LLDA,   -112            /* K*8                        */
        .equ    LLDB,   -120            /* N*8  (= ldc)               */
        .equ    LAROW,  -128            /* A + i*lda                  */
        .equ    LCROW,  -136            /* C + i*ldc                  */
        .equ    LN8,    -144            /* N & ~7                     */
        .equ    LM4,    -152            /* M & ~3                     */
        .equ    Qni,    -160
        .equ    Qnj,    -168
        .equ    Qnk,    -176
        .equ    Qnl,    -184
        .equ    Qnm,    -192
        .equ    QE,     -200

/* ------------------------------------------------------------------ */
/* K48: C[i..i+3][j..j+7] = sum_k A[i..i+3][k] * B[k][j..j+7]         */
/*  in: LAROW, LCROW, %rbx = j                                        */
/*  clobbers rcx,rdx,rsi,rdi,r8,r9,r10,r11,r12, ymm0-15               */
/* ------------------------------------------------------------------ */
        .macro  K48 id
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        movq    LAROW(%rbp), %rdi       /* a ptr row i   */
        movq    LLDA(%rbp), %rdx        /* lda           */
        leaq    (%rdi,%rdx,2), %rsi     /* a ptr row i+2 */
        movq    LB(%rbp), %r8
        leaq    (%r8,%rbx,8), %r8       /* b ptr         */
        movq    LLDB(%rbp), %r9         /* ldb           */
        movq    LK(%rbp), %rcx
        .p2align 4
.L48k\id:
        vbroadcastsd (%rdi), %ymm10
        vbroadcastsd (%rdi,%rdx), %ymm11
        vbroadcastsd (%rsi), %ymm12
        vbroadcastsd (%rsi,%rdx), %ymm13
        vmovupd (%r8), %ymm8
        vmovupd 32(%r8), %ymm9
        vmulpd  %ymm8, %ymm10, %ymm14
        vmulpd  %ymm9, %ymm10, %ymm15
        vaddpd  %ymm14, %ymm0, %ymm0
        vaddpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm8, %ymm11, %ymm14
        vmulpd  %ymm9, %ymm11, %ymm15
        vaddpd  %ymm14, %ymm2, %ymm2
        vaddpd  %ymm15, %ymm3, %ymm3
        vmulpd  %ymm8, %ymm12, %ymm14
        vmulpd  %ymm9, %ymm12, %ymm15
        vaddpd  %ymm14, %ymm4, %ymm4
        vaddpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm8, %ymm13, %ymm14
        vmulpd  %ymm9, %ymm13, %ymm15
        vaddpd  %ymm14, %ymm6, %ymm6
        vaddpd  %ymm15, %ymm7, %ymm7
        addq    $8, %rdi
        addq    $8, %rsi
        addq    %r9, %r8
        decq    %rcx
        jne     .L48k\id
        movq    LCROW(%rbp), %r10
        leaq    (%r10,%rbx,8), %r10
        movq    LLDB(%rbp), %r11
        leaq    (%r11,%r11,2), %r12
        vmovupd %ymm0, (%r10)
        vmovupd %ymm1, 32(%r10)
        vmovupd %ymm2, (%r10,%r11)
        vmovupd %ymm3, 32(%r10,%r11)
        vmovupd %ymm4, (%r10,%r11,2)
        vmovupd %ymm5, 32(%r10,%r11,2)
        vmovupd %ymm6, (%r10,%r12)
        vmovupd %ymm7, 32(%r10,%r12)
        .endm

/* ------------------------------------------------------------------ */
/* K18: one row, 8 columns                                            */
/* ------------------------------------------------------------------ */
        .macro  K18 id
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    LAROW(%rbp), %rdi
        movq    LB(%rbp), %r8
        leaq    (%r8,%rbx,8), %r8
        movq    LLDB(%rbp), %r9
        movq    LK(%rbp), %rcx
        .p2align 4
.L18k\id:
        vbroadcastsd (%rdi), %ymm10
        vmulpd  (%r8), %ymm10, %ymm14
        vmulpd  32(%r8), %ymm10, %ymm15
        vaddpd  %ymm14, %ymm0, %ymm0
        vaddpd  %ymm15, %ymm1, %ymm1
        addq    $8, %rdi
        addq    %r9, %r8
        decq    %rcx
        jne     .L18k\id
        movq    LCROW(%rbp), %r10
        leaq    (%r10,%rbx,8), %r10
        vmovupd %ymm0, (%r10)
        vmovupd %ymm1, 32(%r10)
        .endm

/* ------------------------------------------------------------------ */
/* K14: one row, 4 columns                                            */
/* ------------------------------------------------------------------ */
        .macro  K14 id
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    LAROW(%rbp), %rdi
        movq    LB(%rbp), %r8
        leaq    (%r8,%rbx,8), %r8
        movq    LLDB(%rbp), %r9
        movq    LK(%rbp), %rcx
        .p2align 4
.L14k\id:
        vbroadcastsd (%rdi), %ymm10
        vmulpd  (%r8), %ymm10, %ymm14
        vaddpd  %ymm14, %ymm0, %ymm0
        addq    $8, %rdi
        addq    %r9, %r8
        decq    %rcx
        jne     .L14k\id
        movq    LCROW(%rbp), %r10
        leaq    (%r10,%rbx,8), %r10
        vmovupd %ymm0, (%r10)
        .endm

/* ------------------------------------------------------------------ */
/* K11: one row, one column (scalar)                                  */
/* ------------------------------------------------------------------ */
        .macro  K11 id
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    LAROW(%rbp), %rdi
        movq    LB(%rbp), %r8
        leaq    (%r8,%rbx,8), %r8
        movq    LLDB(%rbp), %r9
        movq    LK(%rbp), %rcx
        .p2align 4
.L11k\id:
        vmovsd  (%rdi), %xmm1
        vmulsd  (%r8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rdi
        addq    %r9, %r8
        decq    %rcx
        jne     .L11k\id
        movq    LCROW(%rbp), %r10
        leaq    (%r10,%rbx,8), %r10
        vmovsd  %xmm0, (%r10)
        .endm

/* ------------------------------------------------------------------ */
/* MM: full matrix multiply   C(MxN) = A(MxK) * B(KxN)                */
/*     reads LM,LN,LK,LA,LB,LC ; uses rax (i) and rbx (j)             */
/* ------------------------------------------------------------------ */
        .macro  MM id
        movq    LN(%rbp), %rax
        shlq    $3, %rax
        movq    %rax, LLDB(%rbp)                /* ldb = ldc = N*8 */
        movq    LK(%rbp), %rax
        shlq    $3, %rax
        movq    %rax, LLDA(%rbp)                /* lda = K*8 */
        movq    LN(%rbp), %rax
        andq    $-8, %rax
        movq    %rax, LN8(%rbp)
        movq    LM(%rbp), %rax
        andq    $-4, %rax
        movq    %rax, LM4(%rbp)

        cmpq    $0, LN8(%rbp)
        je      .LMMc\id                        /* fewer than 8 cols */

/* ---- phase A: 4 rows x 8 cols ---- */
        xorl    %eax, %eax
.LMMa\id:
        cmpq    LM4(%rbp), %rax
        jae     .LMMb0\id
        movq    %rax, %rdx
        imulq   LLDA(%rbp), %rdx
        addq    LA(%rbp), %rdx
        movq    %rdx, LAROW(%rbp)
        movq    %rax, %rdx
        imulq   LLDB(%rbp), %rdx
        addq    LC(%rbp), %rdx
        movq    %rdx, LCROW(%rbp)
        xorl    %ebx, %ebx
.LMMaj\id:
        K48     \id
        addq    $8, %rbx
        cmpq    LN8(%rbp), %rbx
        jb      .LMMaj\id
        addq    $4, %rax
        jmp     .LMMa\id

/* ---- phase B: leftover rows, 8 cols ---- */
.LMMb0\id:
        movq    LM4(%rbp), %rax
.LMMb\id:
        cmpq    LM(%rbp), %rax
        jae     .LMMc\id
        movq    %rax, %rdx
        imulq   LLDA(%rbp), %rdx
        addq    LA(%rbp), %rdx
        movq    %rdx, LAROW(%rbp)
        movq    %rax, %rdx
        imulq   LLDB(%rbp), %rdx
        addq    LC(%rbp), %rdx
        movq    %rdx, LCROW(%rbp)
        xorl    %ebx, %ebx
.LMMbj\id:
        K18     \id
        addq    $8, %rbx
        cmpq    LN8(%rbp), %rbx
        jb      .LMMbj\id
        addq    $1, %rax
        jmp     .LMMb\id

/* ---- phase C: leftover columns (N8 .. N-1), all rows ---- */
.LMMc\id:
        movq    LN(%rbp), %rax
        cmpq    LN8(%rbp), %rax
        je      .LMMz\id
        xorl    %eax, %eax
.LMMci\id:
        cmpq    LM(%rbp), %rax
        jae     .LMMz\id
        movq    %rax, %rdx
        imulq   LLDA(%rbp), %rdx
        addq    LA(%rbp), %rdx
        movq    %rdx, LAROW(%rbp)
        movq    %rax, %rdx
        imulq   LLDB(%rbp), %rdx
        addq    LC(%rbp), %rdx
        movq    %rdx, LCROW(%rbp)
        movq    LN8(%rbp), %rbx
        movq    LN(%rbp), %r13
        subq    $4, %r13                        /* N-4 (signed) */
.LMMc4\id:
        cmpq    %r13, %rbx
        jg      .LMMc1\id
        K14     \id
        addq    $4, %rbx
        jmp     .LMMc4\id
.LMMc1\id:
        cmpq    LN(%rbp), %rbx
        jae     .LMMc9\id
        K11     \id
        addq    $1, %rbx
        jmp     .LMMc1\id
.LMMc9\id:
        addq    $1, %rax
        jmp     .LMMci\id
.LMMz\id:
        .endm

/* ------------------------------------------------------------------ */
        .globl  mm3
        .type   mm3, @function
        .p2align 4
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $208, %rsp

        movq    %rdi, Qni(%rbp)
        movq    %rsi, Qnj(%rbp)
        movq    %rdx, Qnk(%rbp)
        movq    %rcx, Qnl(%rbp)
        movq    %r8,  Qnm(%rbp)
        movq    %r9,  QE(%rbp)

/* ---- E = A * B      (ni x nj) = (ni x nk) * (nk x nj) ---- */
        movq    Qni(%rbp), %rax
        movq    %rax, LM(%rbp)
        movq    Qnj(%rbp), %rax
        movq    %rax, LN(%rbp)
        movq    Qnk(%rbp), %rax
        movq    %rax, LK(%rbp)
        movq    16(%rbp), %rax                  /* A */
        movq    %rax, LA(%rbp)
        movq    24(%rbp), %rax                  /* B */
        movq    %rax, LB(%rbp)
        movq    QE(%rbp), %rax                  /* E */
        movq    %rax, LC(%rbp)
        MM      1

/* ---- F = C * D      (nj x nl) = (nj x nm) * (nm x nl) ---- */
        movq    Qnj(%rbp), %rax
        movq    %rax, LM(%rbp)
        movq    Qnl(%rbp), %rax
        movq    %rax, LN(%rbp)
        movq    Qnm(%rbp), %rax
        movq    %rax, LK(%rbp)
        movq    40(%rbp), %rax                  /* C */
        movq    %rax, LA(%rbp)
        movq    48(%rbp), %rax                  /* D */
        movq    %rax, LB(%rbp)
        movq    32(%rbp), %rax                  /* F */
        movq    %rax, LC(%rbp)
        MM      2

/* ---- G = E * F      (ni x nl) = (ni x nj) * (nj x nl) ---- */
        movq    Qni(%rbp), %rax
        movq    %rax, LM(%rbp)
        movq    Qnl(%rbp), %rax
        movq    %rax, LN(%rbp)
        movq    Qnj(%rbp), %rax
        movq    %rax, LK(%rbp)
        movq    QE(%rbp), %rax                  /* E */
        movq    %rax, LA(%rbp)
        movq    32(%rbp), %rax                  /* F */
        movq    %rax, LB(%rbp)
        movq    56(%rbp), %rax                  /* G */
        movq    %rax, LC(%rbp)
        MM      3

        vzeroupper
        addq    $208, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
