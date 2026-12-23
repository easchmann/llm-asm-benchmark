/* mm2: D = alpha * A * B * C + beta * D
 *
 *   void mm2(long ni, long nj, long nk, long nl,
 *            double alpha, double beta,
 *            double *tmp, const double *A, const double *B,
 *            const double *C, double *D)
 *
 * A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (row major)
 *
 * Implemented as two generic passes of
 *      Y = scale * X * Z + bet * Y
 * with
 *   pass 1:  Y = tmp (zeroed first), X = A,   Z = B, scale = alpha, bet = 0
 *   pass 2:  Y = D,                  X = tmp, Z = C, scale = 1,     bet = beta
 *
 * The kernel is register blocked 4 rows x 8 columns, with 4x4 / 4x1 and
 * 1x4 / 1x1 clean-up paths, and the column loop is blocked (128 doubles)
 * to keep the streamed Z panel cache resident.
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

        .text
        .globl  mm2
        .type   mm2, @function

/* ---- stack frame slot offsets (relative to %rsp after prologue) ---- */
        .equ    ALPHA, 0
        .equ    BETA,  8
        .equ    SCALE, 16
        .equ    BETAC, 24
        .equ    PHASE, 32
        .equ    NI,    40
        .equ    NJ,    48
        .equ    NK,    56
        .equ    NL,    64
        .equ    TMPP,  72
        .equ    APTR,  80
        .equ    BPTR,  88
        .equ    CPTR,  96
        .equ    DPTR,  104
        .equ    ZB,    112
        .equ    YB,    120
        .equ    JB,    128
        .equ    JREM,  136
/* incoming stack arguments after prologue (48 bytes of pushes + 168 frame) */
        .equ    ARG_B, 224
        .equ    ARG_C, 232
        .equ    ARG_D, 240

mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $168, %rsp

        movq    %rdi, NI(%rsp)              /* ni */
        movq    %rsi, NJ(%rsp)              /* nj */
        movq    %rdx, NK(%rsp)              /* nk */
        movq    %rcx, NL(%rsp)              /* nl */
        movq    %r8,  TMPP(%rsp)            /* tmp */
        movq    %r9,  APTR(%rsp)            /* A   */
        movq    ARG_B(%rsp), %rax
        movq    %rax, BPTR(%rsp)            /* B   */
        movq    ARG_C(%rsp), %rax
        movq    %rax, CPTR(%rsp)            /* C   */
        movq    ARG_D(%rsp), %rax
        movq    %rax, DPTR(%rsp)            /* D   */
        vmovsd  %xmm0, ALPHA(%rsp)
        vmovsd  %xmm1, BETA(%rsp)

/* ------------------------------------------------------------------ */
/* zero tmp[0 .. ni*nj-1] so that pass 1 can use bet = 0 safely       */
/* ------------------------------------------------------------------ */
        movq    %rdi, %rax
        imulq   %rsi, %rax                  /* count = ni*nj */
        movq    %r8, %rdx
        vxorpd  %xmm0, %xmm0, %xmm0
.Lzero4:
        cmpq    $4, %rax
        jl      .Lzero1
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        subq    $4, %rax
        jmp     .Lzero4
.Lzero1:
        testq   %rax, %rax
        jz      .Lzerodone
.Lzero1l:
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        decq    %rax
        jnz     .Lzero1l
.Lzerodone:

/* ------------------------------------------------------------------ */
/* pass 1: tmp = alpha * A * B + 0 * tmp                              */
/* ------------------------------------------------------------------ */
        movq    $0, PHASE(%rsp)
        movq    APTR(%rsp), %rbx            /* X = A    */
        movq    BPTR(%rsp), %rbp            /* Z = B    */
        movq    TMPP(%rsp), %r15            /* Y = tmp  */
        movq    NJ(%rsp), %r13
        shlq    $3, %r13                    /* n*8 = nj*8 */
        movq    NK(%rsp), %r14
        shlq    $3, %r14                    /* p*8 = nk*8 */
        movq    ALPHA(%rsp), %rax
        movq    %rax, SCALE(%rsp)
        movq    $0, BETAC(%rsp)
        jmp     .Lkernel

/* ------------------------------------------------------------------ */
/* pass 2: D = 1 * tmp * C + beta * D                                 */
/* ------------------------------------------------------------------ */
.Lphase2:
        movq    $1, PHASE(%rsp)
        movq    TMPP(%rsp), %rbx            /* X = tmp */
        movq    CPTR(%rsp), %rbp            /* Z = C   */
        movq    DPTR(%rsp), %r15            /* Y = D   */
        movq    NL(%rsp), %r13
        shlq    $3, %r13                    /* n*8 = nl*8 */
        movq    NJ(%rsp), %r14
        shlq    $3, %r14                    /* p*8 = nj*8 */
        movabsq $0x3ff0000000000000, %rax   /* 1.0 */
        movq    %rax, SCALE(%rsp)
        movq    BETA(%rsp), %rax
        movq    %rax, BETAC(%rsp)
        jmp     .Lkernel

/* ==================================================================
 * generic kernel:  Y = scale * X * Z + bet * Y
 *   rbx = X base, rbp = Z base, r15 = Y base
 *   r13 = n*8 (row stride of Y and Z, bytes)
 *   r14 = p*8 (row stride of X, bytes)
 *   NI(%rsp) = m (rows)
 * ================================================================== */
.Lkernel:
        vbroadcastsd SCALE(%rsp), %ymm15
        vbroadcastsd BETAC(%rsp), %ymm14

        movq    %r13, JREM(%rsp)            /* bytes of columns left */
        movq    %rbp, ZB(%rsp)
        movq    %r15, YB(%rsp)

.Lkblock:
        movq    JREM(%rsp), %rax
        cmpq    $1024, %rax                 /* 128 doubles per block */
        jle     .Lkb_small
        movq    $1024, %rax
.Lkb_small:
        movq    %rax, JB(%rsp)

        movq    NI(%rsp), %r12              /* rows remaining */
        movq    %rbx, %rsi                  /* X row pointer */
        movq    YB(%rsp), %rdi              /* Y row pointer (block col) */

/* ---------------- 4 rows at a time ---------------- */
.Lkrow4:
        cmpq    $4, %r12
        jl      .Lkrow1
        movq    JB(%rsp), %r11              /* cols left in block (bytes) */
        movq    ZB(%rsp), %r10              /* Z + colblock */
        movq    %rdi, %r9                   /* Y row0 + col */

/* ---- 4 x 8 ---- */
.Lkr4_j8:
        cmpq    $64, %r11
        jl      .Lkr4_j4
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3
        vxorpd  %xmm4, %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5
        vxorpd  %xmm6, %xmm6, %xmm6
        vxorpd  %xmm7, %xmm7, %xmm7
        movq    %r14, %rdx                  /* k bytes remaining */
        movq    %r10, %rax                  /* Z pointer */
        movq    %rsi, %r8                   /* X row0 pointer */
        leaq    (%rsi,%r14,2), %rcx
        addq    %r14, %rcx                  /* X row3 pointer */
.Lkr4_j8_k:
        vmovupd (%rax), %ymm8
        vmovupd 32(%rax), %ymm9
        vbroadcastsd (%r8), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm4, %ymm4
        vbroadcastsd (%r8,%r14), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm1, %ymm1
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm5, %ymm5
        vbroadcastsd (%r8,%r14,2), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6
        vbroadcastsd (%rcx), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7
        addq    $8, %r8
        addq    $8, %rcx
        addq    %r13, %rax
        subq    $8, %rdx
        jnz     .Lkr4_j8_k
        /* store 4 x 8 */
        leaq    (%r9,%r13,2), %rcx
        addq    %r13, %rcx
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm4, %ymm4
        vmovupd (%r9), %ymm10
        vmovupd 32(%r9), %ymm11
        vmulpd  %ymm14, %ymm10, %ymm10
        vmulpd  %ymm14, %ymm11, %ymm11
        vaddpd  %ymm10, %ymm0, %ymm0
        vaddpd  %ymm11, %ymm4, %ymm4
        vmovupd %ymm0, (%r9)
        vmovupd %ymm4, 32(%r9)
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm5, %ymm5
        vmovupd (%r9,%r13), %ymm10
        vmovupd 32(%r9,%r13), %ymm11
        vmulpd  %ymm14, %ymm10, %ymm10
        vmulpd  %ymm14, %ymm11, %ymm11
        vaddpd  %ymm10, %ymm1, %ymm1
        vaddpd  %ymm11, %ymm5, %ymm5
        vmovupd %ymm1, (%r9,%r13)
        vmovupd %ymm5, 32(%r9,%r13)
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm6, %ymm6
        vmovupd (%r9,%r13,2), %ymm10
        vmovupd 32(%r9,%r13,2), %ymm11
        vmulpd  %ymm14, %ymm10, %ymm10
        vmulpd  %ymm14, %ymm11, %ymm11
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm6, %ymm6
        vmovupd %ymm2, (%r9,%r13,2)
        vmovupd %ymm6, 32(%r9,%r13,2)
        vmulpd  %ymm15, %ymm3, %ymm3
        vmulpd  %ymm15, %ymm7, %ymm7
        vmovupd (%rcx), %ymm10
        vmovupd 32(%rcx), %ymm11
        vmulpd  %ymm14, %ymm10, %ymm10
        vmulpd  %ymm14, %ymm11, %ymm11
        vaddpd  %ymm10, %ymm3, %ymm3
        vaddpd  %ymm11, %ymm7, %ymm7
        vmovupd %ymm3, (%rcx)
        vmovupd %ymm7, 32(%rcx)
        addq    $64, %r9
        addq    $64, %r10
        subq    $64, %r11
        jmp     .Lkr4_j8

/* ---- 4 x 4 ---- */
.Lkr4_j4:
        cmpq    $32, %r11
        jl      .Lkr4_j1
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3
        movq    %r14, %rdx
        movq    %r10, %rax
        movq    %rsi, %r8
        leaq    (%rsi,%r14,2), %rcx
        addq    %r14, %rcx
.Lkr4_j4_k:
        vmovupd (%rax), %ymm8
        vbroadcastsd (%r8), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm0, %ymm0
        vbroadcastsd (%r8,%r14), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm1, %ymm1
        vbroadcastsd (%r8,%r14,2), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        vbroadcastsd (%rcx), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm3, %ymm3
        addq    $8, %r8
        addq    $8, %rcx
        addq    %r13, %rax
        subq    $8, %rdx
        jnz     .Lkr4_j4_k
        leaq    (%r9,%r13,2), %rcx
        addq    %r13, %rcx
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd (%r9), %ymm10
        vmulpd  %ymm14, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm0, %ymm0
        vmovupd %ymm0, (%r9)
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd (%r9,%r13), %ymm10
        vmulpd  %ymm14, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm1, %ymm1
        vmovupd %ymm1, (%r9,%r13)
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd (%r9,%r13,2), %ymm10
        vmulpd  %ymm14, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        vmovupd %ymm2, (%r9,%r13,2)
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd (%rcx), %ymm10
        vmulpd  %ymm14, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx)
        addq    $32, %r9
        addq    $32, %r10
        subq    $32, %r11

/* ---- 4 x 1 ---- */
.Lkr4_j1:
        testq   %r11, %r11
        jz      .Lkr4_jdone
.Lkr4_j1_loop:
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3
        movq    %r14, %rdx
        movq    %r10, %rax
        movq    %rsi, %r8
        leaq    (%rsi,%r14,2), %rcx
        addq    %r14, %rcx
.Lkr4_j1_k:
        vmovsd  (%rax), %xmm8
        vmovsd  (%r8), %xmm10
        vmulsd  %xmm8, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm0, %xmm0
        vmovsd  (%r8,%r14), %xmm10
        vmulsd  %xmm8, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm1, %xmm1
        vmovsd  (%r8,%r14,2), %xmm10
        vmulsd  %xmm8, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm2, %xmm2
        vmovsd  (%rcx), %xmm10
        vmulsd  %xmm8, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm3, %xmm3
        addq    $8, %r8
        addq    $8, %rcx
        addq    %r13, %rax
        subq    $8, %rdx
        jnz     .Lkr4_j1_k
        leaq    (%r9,%r13,2), %rcx
        addq    %r13, %rcx
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  (%r9), %xmm10
        vmulsd  %xmm14, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        vmulsd  %xmm15, %xmm1, %xmm1
        vmovsd  (%r9,%r13), %xmm10
        vmulsd  %xmm14, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm1, %xmm1
        vmovsd  %xmm1, (%r9,%r13)
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  (%r9,%r13,2), %xmm10
        vmulsd  %xmm14, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%r13,2)
        vmulsd  %xmm15, %xmm3, %xmm3
        vmovsd  (%rcx), %xmm10
        vmulsd  %xmm14, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx)
        addq    $8, %r9
        addq    $8, %r10
        subq    $8, %r11
        jnz     .Lkr4_j1_loop
.Lkr4_jdone:
        leaq    (%rsi,%r14,4), %rsi         /* X row += 4*p */
        leaq    (%rdi,%r13,4), %rdi         /* Y row += 4*n */
        subq    $4, %r12
        jmp     .Lkrow4

/* ---------------- remaining rows, one at a time ---------------- */
.Lkrow1:
        testq   %r12, %r12
        jz      .Lkrowsdone
        movq    JB(%rsp), %r11
        movq    ZB(%rsp), %r10
        movq    %rdi, %r9

/* ---- 1 x 4 ---- */
.Lkr1_j4:
        cmpq    $32, %r11
        jl      .Lkr1_j1
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r14, %rdx
        movq    %r10, %rax
        movq    %rsi, %r8
.Lkr1_j4_k:
        vbroadcastsd (%r8), %ymm10
        vmulpd  (%rax), %ymm10, %ymm10
        vaddpd  %ymm10, %ymm0, %ymm0
        addq    $8, %r8
        addq    %r13, %rax
        subq    $8, %rdx
        jnz     .Lkr1_j4_k
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd (%r9), %ymm10
        vmulpd  %ymm14, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm0, %ymm0
        vmovupd %ymm0, (%r9)
        addq    $32, %r9
        addq    $32, %r10
        subq    $32, %r11
        jmp     .Lkr1_j4

/* ---- 1 x 1 ---- */
.Lkr1_j1:
        testq   %r11, %r11
        jz      .Lkr1_jdone
.Lkr1_j1_loop:
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r14, %rdx
        movq    %r10, %rax
        movq    %rsi, %r8
.Lkr1_j1_k:
        vmovsd  (%r8), %xmm10
        vmulsd  (%rax), %xmm10, %xmm10
        vaddsd  %xmm10, %xmm0, %xmm0
        addq    $8, %r8
        addq    %r13, %rax
        subq    $8, %rdx
        jnz     .Lkr1_j1_k
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  (%r9), %xmm10
        vmulsd  %xmm14, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %r9
        addq    $8, %r10
        subq    $8, %r11
        jnz     .Lkr1_j1_loop
.Lkr1_jdone:
        addq    %r14, %rsi                  /* X row += p */
        addq    %r13, %rdi                  /* Y row += n */
        decq    %r12
        jmp     .Lkrow1

/* ---------------- next column block ---------------- */
.Lkrowsdone:
        movq    JB(%rsp), %rax
        addq    %rax, ZB(%rsp)
        addq    %rax, YB(%rsp)
        subq    %rax, JREM(%rsp)
        jnz     .Lkblock

        cmpq    $0, PHASE(%rsp)
        je      .Lphase2

        vzeroupper
        addq    $168, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
