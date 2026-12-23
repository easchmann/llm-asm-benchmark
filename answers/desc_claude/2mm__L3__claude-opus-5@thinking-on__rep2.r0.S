/* call-id: 498146
 *
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 *   tmp = alpha * A*B          (ni x nj,  A: ni x nk,  B: nk x nj)
 *   D   = beta*D + tmp*C       (ni x nl,  C: nj x nl)
 *
 * Both phases are the same blocked "C = alpha*A*B + beta*C" kernel,
 * instantiated twice through the GEMM macro below.
 * Register blocking: 4 rows x 8 columns (8 ymm accumulators), k innermost.
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

    .text

/* ---- stack frame layout (offsets from %rbp) ---------------------------- */
    .set L_M,     -48          /* rows of output                           */
    .set L_N,     -56          /* cols of output                           */
    .set L_K,     -64          /* reduction length                         */
    .set L_A,     -72          /* left matrix base   (M x K)               */
    .set L_B,     -80          /* right matrix base  (K x N)               */
    .set L_C,     -88          /* output matrix base (M x N)               */
    .set L_LDA,   -96          /* row stride of A in bytes                 */
    .set L_LDB,   -104         /* row stride of B in bytes                 */
    .set L_LDC,   -112         /* row stride of C in bytes                 */
    .set L_JREM,  -120         /* remaining columns                        */
    .set L_BJ,    -128         /* B + j*8                                  */
    .set L_CJ,    -136         /* C + j*8                                  */
    .set L_IREM,  -144         /* remaining rows                           */
    .set L_AROW,  -152         /* A + i*lda                                */
    .set L_CROW,  -160         /* C + i*ldc + j*8                          */
    .set L_NI,    -168
    .set L_NJ,    -176
    .set L_NK,    -184
    .set L_NL,    -192
    .set L_TMP,   -200
    .set L_AA,    -208
    .set L_BB,    -216
    .set L_CC,    -224
    .set L_DD,    -232
    .set L_ALPHA, -240
    .set L_BETA,  -248

/* ------------------------------------------------------------------------
 * GEMM mode, doalpha
 *   mode    = 1 -> C = beta*C + (result)      (beta broadcast in ymm14)
 *   mode    = 0 -> C = (result)               (C is overwritten)
 *   doalpha = 1 -> result is scaled by alpha  (alpha broadcast in ymm15)
 * ---------------------------------------------------------------------- */
.macro GEMM mode, doalpha

    mov     L_B(%rbp), %rax
    mov     %rax, L_BJ(%rbp)
    mov     L_C(%rbp), %rax
    mov     %rax, L_CJ(%rbp)
    mov     L_N(%rbp), %rax
    mov     %rax, L_JREM(%rbp)

/* ---------------- loop over full 8-wide column blocks ----------------- */
.Ljloop\@:
    cmpq    $8, L_JREM(%rbp)
    jl      .Ljtail\@

    mov     L_A(%rbp), %rax
    mov     %rax, L_AROW(%rbp)
    mov     L_CJ(%rbp), %rax
    mov     %rax, L_CROW(%rbp)
    mov     L_M(%rbp), %rax
    mov     %rax, L_IREM(%rbp)

/* ---------------- 4 rows x 8 cols micro kernel ------------------------ */
.Li4\@:
    cmpq    $4, L_IREM(%rbp)
    jl      .Li1\@

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    mov     L_AROW(%rbp), %r8          /* &A[i][0]                        */
    mov     L_LDA(%rbp), %r11
    lea     (%r8,%r11,2), %r9          /* &A[i+2][0]                      */
    mov     L_BJ(%rbp), %r10           /* &B[0][j]                        */
    mov     L_LDB(%rbp), %r12
    mov     L_K(%rbp), %rcx
.Lk4\@:
    vmovupd (%r10), %ymm8
    vmovupd 32(%r10), %ymm9

    vbroadcastsd (%r8), %ymm10
    vmulpd  %ymm10, %ymm8, %ymm12
    vmulpd  %ymm10, %ymm9, %ymm13
    vaddpd  %ymm12, %ymm0, %ymm0
    vaddpd  %ymm13, %ymm1, %ymm1

    vbroadcastsd (%r8,%r11), %ymm10
    vmulpd  %ymm10, %ymm8, %ymm12
    vmulpd  %ymm10, %ymm9, %ymm13
    vaddpd  %ymm12, %ymm2, %ymm2
    vaddpd  %ymm13, %ymm3, %ymm3

    vbroadcastsd (%r9), %ymm10
    vmulpd  %ymm10, %ymm8, %ymm12
    vmulpd  %ymm10, %ymm9, %ymm13
    vaddpd  %ymm12, %ymm4, %ymm4
    vaddpd  %ymm13, %ymm5, %ymm5

    vbroadcastsd (%r9,%r11), %ymm10
    vmulpd  %ymm10, %ymm8, %ymm12
    vmulpd  %ymm10, %ymm9, %ymm13
    vaddpd  %ymm12, %ymm6, %ymm6
    vaddpd  %ymm13, %ymm7, %ymm7

    add     $8, %r8
    add     $8, %r9
    add     %r12, %r10
    dec     %rcx
    jnz     .Lk4\@

.if \doalpha
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7
.endif

    mov     L_CROW(%rbp), %rdx
    mov     L_LDC(%rbp), %rbx

.if \mode
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmulpd  %ymm14, %ymm8, %ymm8
    vmulpd  %ymm14, %ymm9, %ymm9
    vaddpd  %ymm8, %ymm0, %ymm0
    vaddpd  %ymm9, %ymm1, %ymm1
.endif
    vmovupd %ymm0, (%rdx)
    vmovupd %ymm1, 32(%rdx)
    add     %rbx, %rdx

.if \mode
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmulpd  %ymm14, %ymm8, %ymm8
    vmulpd  %ymm14, %ymm9, %ymm9
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3
.endif
    vmovupd %ymm2, (%rdx)
    vmovupd %ymm3, 32(%rdx)
    add     %rbx, %rdx

.if \mode
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmulpd  %ymm14, %ymm8, %ymm8
    vmulpd  %ymm14, %ymm9, %ymm9
    vaddpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm9, %ymm5, %ymm5
.endif
    vmovupd %ymm4, (%rdx)
    vmovupd %ymm5, 32(%rdx)
    add     %rbx, %rdx

.if \mode
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmulpd  %ymm14, %ymm8, %ymm8
    vmulpd  %ymm14, %ymm9, %ymm9
    vaddpd  %ymm8, %ymm6, %ymm6
    vaddpd  %ymm9, %ymm7, %ymm7
.endif
    vmovupd %ymm6, (%rdx)
    vmovupd %ymm7, 32(%rdx)
    add     %rbx, %rdx

    mov     %rdx, L_CROW(%rbp)
    mov     L_LDA(%rbp), %rax
    shl     $2, %rax
    add     %rax, L_AROW(%rbp)
    subq    $4, L_IREM(%rbp)
    jmp     .Li4\@

/* ---------------- 1 row x 8 cols (row remainder) ---------------------- */
.Li1\@:
    cmpq    $0, L_IREM(%rbp)
    je      .Lidone\@

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    mov     L_AROW(%rbp), %r8
    mov     L_BJ(%rbp), %r10
    mov     L_LDB(%rbp), %r12
    mov     L_K(%rbp), %rcx
.Lk1\@:
    vbroadcastsd (%r8), %ymm10
    vmovupd (%r10), %ymm8
    vmovupd 32(%r10), %ymm9
    vmulpd  %ymm10, %ymm8, %ymm8
    vmulpd  %ymm10, %ymm9, %ymm9
    vaddpd  %ymm8, %ymm0, %ymm0
    vaddpd  %ymm9, %ymm1, %ymm1
    add     $8, %r8
    add     %r12, %r10
    dec     %rcx
    jnz     .Lk1\@

.if \doalpha
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
.endif
    mov     L_CROW(%rbp), %rdx
.if \mode
    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmulpd  %ymm14, %ymm8, %ymm8
    vmulpd  %ymm14, %ymm9, %ymm9
    vaddpd  %ymm8, %ymm0, %ymm0
    vaddpd  %ymm9, %ymm1, %ymm1
.endif
    vmovupd %ymm0, (%rdx)
    vmovupd %ymm1, 32(%rdx)

    mov     L_LDC(%rbp), %rax
    add     %rax, L_CROW(%rbp)
    mov     L_LDA(%rbp), %rax
    add     %rax, L_AROW(%rbp)
    subq    $1, L_IREM(%rbp)
    jmp     .Li1\@

.Lidone\@:
    addq    $64, L_BJ(%rbp)
    addq    $64, L_CJ(%rbp)
    subq    $8, L_JREM(%rbp)
    jmp     .Ljloop\@

/* ---------------- remaining 1..7 columns ------------------------------ */
.Ljtail\@:
    cmpq    $0, L_JREM(%rbp)
    je      .Lgdone\@

    mov     L_A(%rbp), %rax
    mov     %rax, L_AROW(%rbp)
    mov     L_CJ(%rbp), %rax
    mov     %rax, L_CROW(%rbp)
    mov     L_M(%rbp), %rax
    mov     %rax, L_IREM(%rbp)

.Ltrow\@:
    mov     L_JREM(%rbp), %r13         /* columns left in this row        */
    mov     L_BJ(%rbp), %r14           /* &B[0][jj]                       */
    mov     L_CROW(%rbp), %r15         /* &C[i][jj]                       */

.Ltc4\@:
    cmp     $4, %r13
    jl      .Ltc1\@
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     L_AROW(%rbp), %r8
    mov     %r14, %r10
    mov     L_LDB(%rbp), %r12
    mov     L_K(%rbp), %rcx
.Ltk4\@:
    vbroadcastsd (%r8), %ymm10
    vmovupd (%r10), %ymm8
    vmulpd  %ymm10, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0
    add     $8, %r8
    add     %r12, %r10
    dec     %rcx
    jnz     .Ltk4\@
.if \doalpha
    vmulpd  %ymm15, %ymm0, %ymm0
.endif
.if \mode
    vmovupd (%r15), %ymm8
    vmulpd  %ymm14, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0
.endif
    vmovupd %ymm0, (%r15)
    add     $32, %r14
    add     $32, %r15
    sub     $4, %r13
    jmp     .Ltc4\@

.Ltc1\@:
    test    %r13, %r13
    jz      .Ltcd\@
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     L_AROW(%rbp), %r8
    mov     %r14, %r10
    mov     L_LDB(%rbp), %r12
    mov     L_K(%rbp), %rcx
.Ltk1\@:
    vmovsd  (%r8), %xmm10
    vmovsd  (%r10), %xmm8
    vmulsd  %xmm10, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    add     $8, %r8
    add     %r12, %r10
    dec     %rcx
    jnz     .Ltk1\@
.if \doalpha
    vmulsd  %xmm15, %xmm0, %xmm0
.endif
.if \mode
    vmovsd  (%r15), %xmm8
    vmulsd  %xmm14, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
.endif
    vmovsd  %xmm0, (%r15)
    add     $8, %r14
    add     $8, %r15
    dec     %r13
    jmp     .Ltc1\@

.Ltcd\@:
    mov     L_LDA(%rbp), %rax
    add     %rax, L_AROW(%rbp)
    mov     L_LDC(%rbp), %rax
    add     %rax, L_CROW(%rbp)
    subq    $1, L_IREM(%rbp)
    jnz     .Ltrow\@

.Lgdone\@:
.endm

/* ----------------------------------------------------------------------- */
    .globl mm2
    .type  mm2, @function
mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $272, %rsp

    /* save incoming arguments */
    mov     %rdi, L_NI(%rbp)
    mov     %rsi, L_NJ(%rbp)
    mov     %rdx, L_NK(%rbp)
    mov     %rcx, L_NL(%rbp)
    vmovsd  %xmm0, L_ALPHA(%rbp)
    vmovsd  %xmm1, L_BETA(%rbp)
    mov     %r8,  L_TMP(%rbp)
    mov     %r9,  L_AA(%rbp)
    mov     16(%rbp), %rax
    mov     %rax, L_BB(%rbp)
    mov     24(%rbp), %rax
    mov     %rax, L_CC(%rbp)
    mov     32(%rbp), %rax
    mov     %rax, L_DD(%rbp)

    /* -------- phase 1:  tmp = alpha * A * B  -------- */
    mov     L_NI(%rbp), %rax
    mov     %rax, L_M(%rbp)
    mov     L_NJ(%rbp), %rax
    mov     %rax, L_N(%rbp)
    mov     L_NK(%rbp), %rax
    mov     %rax, L_K(%rbp)
    mov     L_AA(%rbp), %rax
    mov     %rax, L_A(%rbp)
    mov     L_BB(%rbp), %rax
    mov     %rax, L_B(%rbp)
    mov     L_TMP(%rbp), %rax
    mov     %rax, L_C(%rbp)
    mov     L_NK(%rbp), %rax
    shl     $3, %rax
    mov     %rax, L_LDA(%rbp)
    mov     L_NJ(%rbp), %rax
    shl     $3, %rax
    mov     %rax, L_LDB(%rbp)
    mov     %rax, L_LDC(%rbp)

    vbroadcastsd L_ALPHA(%rbp), %ymm15
    GEMM    0, 1

    /* -------- phase 2:  D = beta*D + tmp * C  -------- */
    mov     L_NI(%rbp), %rax
    mov     %rax, L_M(%rbp)
    mov     L_NL(%rbp), %rax
    mov     %rax, L_N(%rbp)
    mov     L_NJ(%rbp), %rax
    mov     %rax, L_K(%rbp)
    mov     L_TMP(%rbp), %rax
    mov     %rax, L_A(%rbp)
    mov     L_CC(%rbp), %rax
    mov     %rax, L_B(%rbp)
    mov     L_DD(%rbp), %rax
    mov     %rax, L_C(%rbp)
    mov     L_NJ(%rbp), %rax
    shl     $3, %rax
    mov     %rax, L_LDA(%rbp)
    mov     L_NL(%rbp), %rax
    shl     $3, %rax
    mov     %rax, L_LDB(%rbp)
    mov     %rax, L_LDC(%rbp)

    vbroadcastsd L_BETA(%rbp), %ymm14
    GEMM    1, 0

    vzeroupper
    add     $272, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
