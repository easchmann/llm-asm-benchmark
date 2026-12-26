/* gemm.S -- void gemm(long ni, long nj, long nk, double alpha, double beta,
 *                     double *C, const double *A, const double *B)
 *
 *   for (i) { for (j) C[i*nj+j] *= beta;
 *             for (k) for (j) C[i*nj+j] += alpha*A[i*nk+k]*B[k*nj+j]; }
 *
 * Strategy:
 *   - outer blocking over columns of C/B (panels of 256 doubles) so that the
 *     working set of B stays close to the core while i is iterated,
 *   - for every row of C: scale by beta, then accumulate 4 k-steps at a time
 *     (reduces C load/store traffic 4x), inner j loop unrolled 4x256 bits,
 *   - accumulation order per C element is identical to the reference code
 *     (c = ((((c*beta) + a0*b0) + a1*b1) + ...)), so results are bit-exact.
 *   - Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 *
 * System V AMD64: rdi=ni rsi=nj rdx=nk xmm0=alpha xmm1=beta rcx=C r8=A r9=B
 *
 * stack frame (rsp relative):
 *    0 : ni
 *    8 : nj*8
 *   16 : nk*8
 *   24 : C base
 *   32 : A base
 *   40 : B base
 *   48 : alpha
 *   56 : beta
 *   64 : nk
 *   72 : remaining column bytes
 *   80 : Cp   (C base + panel column offset)
 *   88 : Bp   (B base + panel column offset)
 *   96 : current panel length in bytes
 */

    .text
    .globl gemm
    .type   gemm, @function

#define PANEL_BYTES 2048        /* 256 doubles per column panel */

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp

    movq    %rdi, 0(%rsp)           /* ni    */
    movq    %rdx, 64(%rsp)          /* nk    */
    movq    %rcx, 24(%rsp)          /* C     */
    movq    %rcx, 80(%rsp)          /* Cp    */
    movq    %r8,  32(%rsp)          /* A     */
    movq    %r9,  40(%rsp)          /* B     */
    movq    %r9,  88(%rsp)          /* Bp    */
    vmovsd  %xmm0, 48(%rsp)         /* alpha */
    vmovsd  %xmm1, 56(%rsp)         /* beta  */

    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, 8(%rsp)           /* nj*8  */
    movq    %rax, 72(%rsp)          /* remaining column bytes */
    movq    %rdx, %rbx
    shlq    $3, %rbx
    movq    %rbx, 16(%rsp)          /* nk*8  */

    /* row-stride multiples kept in registers for the whole run */
    movq    %rax, %r14              /* 1 * nj*8 */
    leaq    (%r14,%r14), %r15       /* 2 * nj*8 */
    leaq    (%r15,%r14), %r12       /* 3 * nj*8 */
    leaq    (%r15,%r15), %r8        /* 4 * nj*8 */

/* ------------------------------------------------------------------ */
/* column panel loop                                                   */
/* ------------------------------------------------------------------ */
.Lpanel:
    movq    72(%rsp), %rax
    testq   %rax, %rax
    jle     .Ldone
    movq    $PANEL_BYTES, %rbx
    cmpq    %rbx, %rax
    cmovgq  %rbx, %rax
    movq    %rax, 96(%rsp)          /* jlen bytes */

    movq    0(%rsp), %rdi           /* i counter   */
    movq    80(%rsp), %rsi          /* C row ptr   */
    movq    32(%rsp), %rax          /* A elem ptr  */

/* ------------------------------------------------------------------ */
/* row loop                                                            */
/* ------------------------------------------------------------------ */
.Li_loop:
    /* ---- C[row] *= beta over the panel ---- */
    vbroadcastsd 56(%rsp), %ymm14
    movq    %rsi, %r10
    movq    96(%rsp), %r13
.Lsc_4:
    cmpq    $128, %r13
    jl      .Lsc_1
    vmulpd    (%r10), %ymm14, %ymm0
    vmulpd  32(%r10), %ymm14, %ymm1
    vmulpd  64(%r10), %ymm14, %ymm2
    vmulpd  96(%r10), %ymm14, %ymm3
    vmovupd %ymm0,   (%r10)
    vmovupd %ymm1, 32(%r10)
    vmovupd %ymm2, 64(%r10)
    vmovupd %ymm3, 96(%r10)
    addq    $128, %r10
    subq    $128, %r13
    jmp     .Lsc_4
.Lsc_1:
    cmpq    $32, %r13
    jl      .Lsc_s
    vmulpd  (%r10), %ymm14, %ymm0
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    subq    $32, %r13
    jmp     .Lsc_1
.Lsc_s:
    testq   %r13, %r13
    jle     .Lk_setup
    vmulsd  (%r10), %xmm14, %xmm0
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    subq    $8, %r13
    jmp     .Lsc_s

/* ---- accumulation over k ---- */
.Lk_setup:
    movq    64(%rsp), %r11          /* k counter */
    movq    88(%rsp), %rdx          /* B row ptr (panel) */
    vbroadcastsd 48(%rsp), %ymm15   /* alpha */

.Lk4:
    cmpq    $4, %r11
    jl      .Lk1

    vbroadcastsd   (%rax), %ymm8
    vbroadcastsd  8(%rax), %ymm9
    vbroadcastsd 16(%rax), %ymm10
    vbroadcastsd 24(%rax), %ymm11
    vmulpd  %ymm15, %ymm8,  %ymm8   /* a0 = alpha*A[i][k+0] */
    vmulpd  %ymm15, %ymm9,  %ymm9
    vmulpd  %ymm15, %ymm10, %ymm10
    vmulpd  %ymm15, %ymm11, %ymm11

    movq    %rsi, %r10              /* C cursor */
    movq    %rdx, %rcx              /* B cursor */
    movq    96(%rsp), %r13

.Lj4_16:
    cmpq    $128, %r13
    jl      .Lj4_4
    vmovupd   (%r10), %ymm0
    vmovupd 32(%r10), %ymm1
    vmovupd 64(%r10), %ymm2
    vmovupd 96(%r10), %ymm3
    /* k+0 */
    vmulpd    (%rcx), %ymm8, %ymm4
    vmulpd  32(%rcx), %ymm8, %ymm5
    vmulpd  64(%rcx), %ymm8, %ymm6
    vmulpd  96(%rcx), %ymm8, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    /* k+1 */
    vmulpd    (%rcx,%r14), %ymm9, %ymm4
    vmulpd  32(%rcx,%r14), %ymm9, %ymm5
    vmulpd  64(%rcx,%r14), %ymm9, %ymm6
    vmulpd  96(%rcx,%r14), %ymm9, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    /* k+2 */
    vmulpd    (%rcx,%r15), %ymm10, %ymm4
    vmulpd  32(%rcx,%r15), %ymm10, %ymm5
    vmulpd  64(%rcx,%r15), %ymm10, %ymm6
    vmulpd  96(%rcx,%r15), %ymm10, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    /* k+3 */
    vmulpd    (%rcx,%r12), %ymm11, %ymm4
    vmulpd  32(%rcx,%r12), %ymm11, %ymm5
    vmulpd  64(%rcx,%r12), %ymm11, %ymm6
    vmulpd  96(%rcx,%r12), %ymm11, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    vmovupd %ymm0,   (%r10)
    vmovupd %ymm1, 32(%r10)
    vmovupd %ymm2, 64(%r10)
    vmovupd %ymm3, 96(%r10)
    addq    $128, %r10
    addq    $128, %rcx
    subq    $128, %r13
    jmp     .Lj4_16

.Lj4_4:
    cmpq    $32, %r13
    jl      .Lj4_s
    vmovupd (%r10), %ymm0
    vmulpd  (%rcx), %ymm8, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  (%rcx,%r14), %ymm9, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  (%rcx,%r15), %ymm10, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  (%rcx,%r12), %ymm11, %ymm7
    vaddpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    addq    $32, %rcx
    subq    $32, %r13
    jmp     .Lj4_4

.Lj4_s:
    testq   %r13, %r13
    jle     .Lk4_next
    vmovsd  (%r10), %xmm0
    vmulsd  (%rcx), %xmm8, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  (%rcx,%r14), %xmm9, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  (%rcx,%r15), %xmm10, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  (%rcx,%r12), %xmm11, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    addq    $8, %rcx
    subq    $8, %r13
    jmp     .Lj4_s

.Lk4_next:
    addq    $32, %rax               /* 4 elements of A */
    addq    %r8, %rdx               /* 4 rows of B     */
    subq    $4, %r11
    jmp     .Lk4

/* ---- remaining 1..3 values of k ---- */
.Lk1:
    testq   %r11, %r11
    jle     .Li_next

    vbroadcastsd (%rax), %ymm8
    vmulpd  %ymm15, %ymm8, %ymm8

    movq    %rsi, %r10
    movq    %rdx, %rcx
    movq    96(%rsp), %r13

.Lj1_16:
    cmpq    $128, %r13
    jl      .Lj1_4
    vmulpd    (%rcx), %ymm8, %ymm4
    vmulpd  32(%rcx), %ymm8, %ymm5
    vmulpd  64(%rcx), %ymm8, %ymm6
    vmulpd  96(%rcx), %ymm8, %ymm7
    vaddpd    (%r10), %ymm4, %ymm4
    vaddpd  32(%r10), %ymm5, %ymm5
    vaddpd  64(%r10), %ymm6, %ymm6
    vaddpd  96(%r10), %ymm7, %ymm7
    vmovupd %ymm4,   (%r10)
    vmovupd %ymm5, 32(%r10)
    vmovupd %ymm6, 64(%r10)
    vmovupd %ymm7, 96(%r10)
    addq    $128, %r10
    addq    $128, %rcx
    subq    $128, %r13
    jmp     .Lj1_16

.Lj1_4:
    cmpq    $32, %r13
    jl      .Lj1_s
    vmulpd  (%rcx), %ymm8, %ymm4
    vaddpd  (%r10), %ymm4, %ymm4
    vmovupd %ymm4, (%r10)
    addq    $32, %r10
    addq    $32, %rcx
    subq    $32, %r13
    jmp     .Lj1_4

.Lj1_s:
    testq   %r13, %r13
    jle     .Lk1_next
    vmulsd  (%rcx), %xmm8, %xmm4
    vaddsd  (%r10), %xmm4, %xmm4
    vmovsd  %xmm4, (%r10)
    addq    $8, %r10
    addq    $8, %rcx
    subq    $8, %r13
    jmp     .Lj1_s

.Lk1_next:
    addq    $8, %rax
    addq    %r14, %rdx
    decq    %r11
    jmp     .Lk1

.Li_next:
    addq    %r14, %rsi              /* next row of C  */
                                    /* rax already advanced by nk*8 */
    decq    %rdi
    jnz     .Li_loop

    /* next column panel */
    movq    96(%rsp), %rax
    addq    %rax, 80(%rsp)
    addq    %rax, 88(%rsp)
    subq    %rax, 72(%rsp)
    jmp     .Lpanel

.Ldone:
    vzeroupper
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
