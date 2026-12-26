/* gemm: C = alpha*A*B + beta*C
 *   void gemm(long ni, long nj, long nk, double alpha, double beta,
 *             double *C, const double *A, const double *B)
 *
 *   rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta
 *   rcx=C   r8=A    r9=B
 *
 * A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
 *
 * Strategy:
 *   1) scale all of C by beta in one contiguous pass (AVX, 4 doubles/iter)
 *   2) accumulate A*B with a 4-rows x 8-columns register-blocked kernel
 *      (8 ymm accumulators), applying alpha when writing back.
 *      Column remainders use 4-wide and scalar kernels; the row remainder
 *      (ni mod 4) uses a simple streaming path.
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 *
 * stack frame (160 bytes):
 *    0: ni        8: nj        16: nk       24: C
 *   32: A        40: B         48: alpha    56: beta
 *   64: i0       72: j0        80: nj*8     88: nk*8
 *   96: 3*nk*8  104: (unused) 112: pC row  120: pA row
 */

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $160, %rsp

    movq    %rdi, 0(%rsp)           /* ni    */
    movq    %rsi, 8(%rsp)           /* nj    */
    movq    %rdx, 16(%rsp)          /* nk    */
    movq    %rcx, 24(%rsp)          /* C     */
    movq    %r8,  32(%rsp)          /* A     */
    movq    %r9,  40(%rsp)          /* B     */
    vmovsd  %xmm0, 48(%rsp)         /* alpha */
    vmovsd  %xmm1, 56(%rsp)         /* beta  */

    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, 80(%rsp)          /* nj*8  (row stride of C and B) */
    movq    %rdx, %rax
    shlq    $3, %rax
    movq    %rax, 88(%rsp)          /* nk*8  (row stride of A)       */
    leaq    (%rax,%rax,2), %rdx
    movq    %rdx, 96(%rsp)          /* 3*nk*8                        */

/* ------------------------------------------------------------------ */
/* Phase 1:  C <- beta * C                                            */
/* ------------------------------------------------------------------ */
    movq    0(%rsp), %rax
    imulq   8(%rsp), %rax           /* total = ni*nj elements */
    vbroadcastsd 56(%rsp), %ymm1    /* beta broadcast         */
    movq    24(%rsp), %r10          /* C                      */
    xorq    %r11, %r11
    movq    %rax, %r12
    andq    $-4, %r12               /* vectorized element count */
    cmpq    %r12, %r11
    jae     .Lb_tail
.Lb_vec:
    vmulpd  (%r10,%r11,8), %ymm1, %ymm0
    vmovupd %ymm0, (%r10,%r11,8)
    addq    $4, %r11
    cmpq    %r12, %r11
    jb      .Lb_vec
.Lb_tail:
    cmpq    %rax, %r11
    jae     .Lb_done
.Lb_sc:
    vmulsd  (%r10,%r11,8), %xmm1, %xmm0
    vmovsd  %xmm0, (%r10,%r11,8)
    incq    %r11
    cmpq    %rax, %r11
    jb      .Lb_sc
.Lb_done:

/* ------------------------------------------------------------------ */
/* Phase 2:  C <- C + alpha * A * B                                   */
/* ------------------------------------------------------------------ */
    vbroadcastsd 48(%rsp), %ymm12   /* alpha broadcast (reserved) */
    movq    $0, 64(%rsp)            /* i0 = 0 */

.Liloop:
    movq    0(%rsp), %rdx
    subq    64(%rsp), %rdx          /* rows remaining */
    je      .Ldone
    movq    80(%rsp), %r12          /* nj*8   */
    movq    88(%rsp), %r14          /* nk*8   */
    movq    96(%rsp), %r15          /* 3*nk*8 */
    cmpq    $4, %rdx
    jb      .Lrow_rem

    /* pC row base = C + i0*nj*8 */
    movq    64(%rsp), %rax
    imulq   %r12, %rax
    addq    24(%rsp), %rax
    movq    %rax, 112(%rsp)
    /* pA row base = A + i0*nk*8 */
    movq    64(%rsp), %rax
    imulq   %r14, %rax
    addq    32(%rsp), %rax
    movq    %rax, 120(%rsp)

    movq    $0, 72(%rsp)            /* j0 = 0 */

.Ljloop:
    movq    8(%rsp), %rdx
    subq    72(%rsp), %rdx          /* columns remaining */
    je      .Lj_done
    movq    72(%rsp), %rcx
    shlq    $3, %rcx                /* j0*8 */
    movq    112(%rsp), %rbx
    addq    %rcx, %rbx              /* pC = Crow + j0*8 */
    movq    40(%rsp), %rbp
    addq    %rcx, %rbp              /* pB = B + j0*8    */
    cmpq    $8, %rdx
    jae     .Lkern8
    cmpq    $4, %rdx
    jae     .Lkern4
    jmp     .Lkern1

/* ---------------- 4 rows x 8 columns micro-kernel ---------------- */
.Lkern8:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    movq    16(%rsp), %r13          /* k counter */
    movq    120(%rsp), %rax         /* pA        */
    movq    %rbp, %rcx              /* pB        */
.Lk8_loop:
    vmovupd (%rcx), %ymm8
    vmovupd 32(%rcx), %ymm9

    vbroadcastsd (%rax), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm0, %ymm0
    vmulpd  %ymm9, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm1, %ymm1

    vbroadcastsd (%rax,%r14,1), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm2, %ymm2
    vmulpd  %ymm9, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm3, %ymm3

    vbroadcastsd (%rax,%r14,2), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5

    vbroadcastsd (%rax,%r15,1), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm6, %ymm6
    vmulpd  %ymm9, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm7, %ymm7

    addq    $8, %rax
    addq    %r12, %rcx
    decq    %r13
    jnz     .Lk8_loop

    movq    %rbx, %r13
    vmulpd  %ymm12, %ymm0, %ymm0
    vaddpd  (%r13), %ymm0, %ymm0
    vmovupd %ymm0, (%r13)
    vmulpd  %ymm12, %ymm1, %ymm1
    vaddpd  32(%r13), %ymm1, %ymm1
    vmovupd %ymm1, 32(%r13)
    addq    %r12, %r13
    vmulpd  %ymm12, %ymm2, %ymm2
    vaddpd  (%r13), %ymm2, %ymm2
    vmovupd %ymm2, (%r13)
    vmulpd  %ymm12, %ymm3, %ymm3
    vaddpd  32(%r13), %ymm3, %ymm3
    vmovupd %ymm3, 32(%r13)
    addq    %r12, %r13
    vmulpd  %ymm12, %ymm4, %ymm4
    vaddpd  (%r13), %ymm4, %ymm4
    vmovupd %ymm4, (%r13)
    vmulpd  %ymm12, %ymm5, %ymm5
    vaddpd  32(%r13), %ymm5, %ymm5
    vmovupd %ymm5, 32(%r13)
    addq    %r12, %r13
    vmulpd  %ymm12, %ymm6, %ymm6
    vaddpd  (%r13), %ymm6, %ymm6
    vmovupd %ymm6, (%r13)
    vmulpd  %ymm12, %ymm7, %ymm7
    vaddpd  32(%r13), %ymm7, %ymm7
    vmovupd %ymm7, 32(%r13)

    addq    $8, 72(%rsp)
    jmp     .Ljloop

/* ---------------- 4 rows x 4 columns micro-kernel ---------------- */
.Lkern4:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    16(%rsp), %r13
    movq    120(%rsp), %rax
    movq    %rbp, %rcx
.Lk4_loop:
    vmovupd (%rcx), %ymm8
    vbroadcastsd (%rax), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm0, %ymm0
    vbroadcastsd (%rax,%r14,1), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm1, %ymm1
    vbroadcastsd (%rax,%r14,2), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm2, %ymm2
    vbroadcastsd (%rax,%r15,1), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm3, %ymm3
    addq    $8, %rax
    addq    %r12, %rcx
    decq    %r13
    jnz     .Lk4_loop

    movq    %rbx, %r13
    vmulpd  %ymm12, %ymm0, %ymm0
    vaddpd  (%r13), %ymm0, %ymm0
    vmovupd %ymm0, (%r13)
    addq    %r12, %r13
    vmulpd  %ymm12, %ymm1, %ymm1
    vaddpd  (%r13), %ymm1, %ymm1
    vmovupd %ymm1, (%r13)
    addq    %r12, %r13
    vmulpd  %ymm12, %ymm2, %ymm2
    vaddpd  (%r13), %ymm2, %ymm2
    vmovupd %ymm2, (%r13)
    addq    %r12, %r13
    vmulpd  %ymm12, %ymm3, %ymm3
    vaddpd  (%r13), %ymm3, %ymm3
    vmovupd %ymm3, (%r13)

    addq    $4, 72(%rsp)
    jmp     .Ljloop

/* ------------- 4 rows x 1 column (1..3 leftover columns) --------- */
.Lkern1:
.Lk1_col:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    movq    16(%rsp), %r13
    movq    120(%rsp), %rax
    movq    %rbp, %rcx
.Lk1_k:
    vmovsd  (%rcx), %xmm8
    vmovsd  (%rax), %xmm10
    vmulsd  %xmm8, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm0, %xmm0
    vmovsd  (%rax,%r14,1), %xmm10
    vmulsd  %xmm8, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    vmovsd  (%rax,%r14,2), %xmm10
    vmulsd  %xmm8, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm2, %xmm2
    vmovsd  (%rax,%r15,1), %xmm10
    vmulsd  %xmm8, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm3, %xmm3
    addq    $8, %rax
    addq    %r12, %rcx
    decq    %r13
    jnz     .Lk1_k

    movq    %rbx, %r13
    vmulsd  %xmm12, %xmm0, %xmm0
    vaddsd  (%r13), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)
    addq    %r12, %r13
    vmulsd  %xmm12, %xmm1, %xmm1
    vaddsd  (%r13), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13)
    addq    %r12, %r13
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  (%r13), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13)
    addq    %r12, %r13
    vmulsd  %xmm12, %xmm3, %xmm3
    vaddsd  (%r13), %xmm3, %xmm3
    vmovsd  %xmm3, (%r13)

    addq    $8, %rbx
    addq    $8, %rbp
    decq    %rdx
    jnz     .Lk1_col

.Lj_done:
    addq    $4, 64(%rsp)
    jmp     .Liloop

/* ------------------------------------------------------------------ */
/* Row remainder (1..3 rows): simple streaming update                 */
/*   for each row i, for each k: t = alpha*A[i][k];                    */
/*                              C[i][*] += t * B[k][*]                 */
/* ------------------------------------------------------------------ */
.Lrow_rem:
    movq    64(%rsp), %rax
    imulq   %r12, %rax
    addq    24(%rsp), %rax
    movq    %rax, %rbx              /* pC row */
    movq    64(%rsp), %rax
    imulq   %r14, %rax
    addq    32(%rsp), %rax
    movq    %rax, %rdi              /* pA row */
    movq    0(%rsp), %r10
    subq    64(%rsp), %r10          /* rows left (1..3) */
.Lrr_i:
    movq    16(%rsp), %r13          /* nk */
    movq    40(%rsp), %rbp          /* B  */
    movq    %rdi, %rax              /* pA */
.Lrr_k:
    vmovsd  (%rax), %xmm1
    vmulsd  48(%rsp), %xmm1, %xmm1  /* t = alpha * A[i][k] */
    vbroadcastsd %xmm1, %ymm1
    xorq    %rsi, %rsi
    movq    8(%rsp), %rdx
    andq    $-4, %rdx
    shlq    $3, %rdx                /* vector byte count */
    cmpq    %rdx, %rsi
    jae     .Lrr_jt
.Lrr_jv:
    vmulpd  (%rbp,%rsi), %ymm1, %ymm2
    vaddpd  (%rbx,%rsi), %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rsi)
    addq    $32, %rsi
    cmpq    %rdx, %rsi
    jb      .Lrr_jv
.Lrr_jt:
    cmpq    %r12, %rsi
    jae     .Lrr_jd
.Lrr_js:
    vmulsd  (%rbp,%rsi), %xmm1, %xmm2
    vaddsd  (%rbx,%rsi), %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%rsi)
    addq    $8, %rsi
    cmpq    %r12, %rsi
    jb      .Lrr_js
.Lrr_jd:
    addq    %r12, %rbp
    addq    $8, %rax
    decq    %r13
    jnz     .Lrr_k
    addq    %r12, %rbx
    addq    %r14, %rdi
    decq    %r10
    jnz     .Lrr_i

.Ldone:
    vzeroupper
    addq    $160, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
