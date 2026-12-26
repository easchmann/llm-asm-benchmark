/* gemm: C = beta*C + alpha*A*B, row-major, AVX/AVX2 (no FMA, no AVX-512)
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta  rcx=C  r8=A  r9=B
 *
 * The accumulation order over k is kept strictly sequential, so the
 * result is bit-identical to the scalar reference loop.
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Lret
        testq   %rsi, %rsi
        jle     .Lret

        vbroadcastsd %xmm0, %ymm15          /* alpha */
        vbroadcastsd %xmm1, %ymm14          /* beta  */

        movq    %rsi, %r12
        shlq    $3, %r12                    /* njb = nj*8 (row stride C,B) */

        xorq    %rax, %rax
        testq   %rdx, %rdx
        cmovleq %rax, %rdx                  /* clamp nk to >= 0 */
        movq    %rdx, %r13
        shlq    $3, %r13                    /* nkb = nk*8 (row stride A) */

        movq    %rdi, %rax
        imulq   %r12, %rax
        addq    %rcx, %rax
        movq    %rax, %rdi                  /* Cend = C + ni*nj*8 */

        movq    %rcx, %r11                  /* Crow = C */
        movq    %r8,  %r14                  /* ap   = A */

/* ======================= loop over i ======================= */
.Li:
        /* ---- C[i][*] *= beta ---- */
        xorq    %rbx, %rbx
        movq    %rsi, %rbp
        andq    $-8, %rbp
        jz      .Lbs4
.Lbs8:
        vmulpd  (%r11,%rbx,8),   %ymm14, %ymm0
        vmulpd  32(%r11,%rbx,8), %ymm14, %ymm1
        vmovupd %ymm0, (%r11,%rbx,8)
        vmovupd %ymm1, 32(%r11,%rbx,8)
        addq    $8, %rbx
        cmpq    %rbp, %rbx
        jb      .Lbs8
.Lbs4:
        leaq    4(%rbx), %rbp
        cmpq    %rsi, %rbp
        jg      .Lbs1
        vmulpd  (%r11,%rbx,8), %ymm14, %ymm0
        vmovupd %ymm0, (%r11,%rbx,8)
        movq    %rbp, %rbx
.Lbs1:
        cmpq    %rsi, %rbx
        jge     .Lkinit
.Lbs1l:
        vmulsd  (%r11,%rbx,8), %xmm14, %xmm0
        vmovsd  %xmm0, (%r11,%rbx,8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jl      .Lbs1l

/* ---- k loops ---- */
.Lkinit:
        leaq    (%r14,%r13), %rdx           /* Aend = ap + nk*8 */
        movq    %r9, %rax                   /* b0 = B */

/* ---------- 4 values of k at a time ---------- */
.Lk4chk:
        leaq    32(%r14), %r15
        cmpq    %rdx, %r15
        ja      .Lk1chk

        vbroadcastsd (%r14),   %ymm10
        vbroadcastsd 8(%r14),  %ymm11
        vbroadcastsd 16(%r14), %ymm12
        vbroadcastsd 24(%r14), %ymm13
        vmulpd  %ymm15, %ymm10, %ymm10      /* alpha*A[i][k+0] */
        vmulpd  %ymm15, %ymm11, %ymm11
        vmulpd  %ymm15, %ymm12, %ymm12
        vmulpd  %ymm15, %ymm13, %ymm13

        leaq    (%rax,%r12), %rcx           /* b1 */
        leaq    (%rcx,%r12), %r8            /* b2 */
        leaq    (%r8,%r12),  %r10           /* b3 */

        xorq    %rbx, %rbx
        movq    %rsi, %rbp
        andq    $-16, %rbp
        jz      .Lk4j4

.Lk4j16:
        vmovupd (%r11,%rbx,8),   %ymm0
        vmovupd 32(%r11,%rbx,8), %ymm1
        vmovupd 64(%r11,%rbx,8), %ymm2
        vmovupd 96(%r11,%rbx,8), %ymm3

        vmulpd  (%rax,%rbx,8),   %ymm10, %ymm4
        vmulpd  32(%rax,%rbx,8), %ymm10, %ymm5
        vmulpd  64(%rax,%rbx,8), %ymm10, %ymm6
        vmulpd  96(%rax,%rbx,8), %ymm10, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        vmulpd  (%rcx,%rbx,8),   %ymm11, %ymm4
        vmulpd  32(%rcx,%rbx,8), %ymm11, %ymm5
        vmulpd  64(%rcx,%rbx,8), %ymm11, %ymm6
        vmulpd  96(%rcx,%rbx,8), %ymm11, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        vmulpd  (%r8,%rbx,8),    %ymm12, %ymm4
        vmulpd  32(%r8,%rbx,8),  %ymm12, %ymm5
        vmulpd  64(%r8,%rbx,8),  %ymm12, %ymm6
        vmulpd  96(%r8,%rbx,8),  %ymm12, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        vmulpd  (%r10,%rbx,8),   %ymm13, %ymm4
        vmulpd  32(%r10,%rbx,8), %ymm13, %ymm5
        vmulpd  64(%r10,%rbx,8), %ymm13, %ymm6
        vmulpd  96(%r10,%rbx,8), %ymm13, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        vmovupd %ymm0, (%r11,%rbx,8)
        vmovupd %ymm1, 32(%r11,%rbx,8)
        vmovupd %ymm2, 64(%r11,%rbx,8)
        vmovupd %ymm3, 96(%r11,%rbx,8)

        addq    $16, %rbx
        cmpq    %rbp, %rbx
        jb      .Lk4j16

.Lk4j4:
        leaq    4(%rbx), %rbp
        cmpq    %rsi, %rbp
        jg      .Lk4j1
.Lk4j4l:
        vmovupd (%r11,%rbx,8), %ymm0
        vmulpd  (%rax,%rbx,8), %ymm10, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  (%rcx,%rbx,8), %ymm11, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  (%r8,%rbx,8),  %ymm12, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  (%r10,%rbx,8), %ymm13, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rbx,8)
        movq    %rbp, %rbx
        leaq    4(%rbx), %rbp
        cmpq    %rsi, %rbp
        jle     .Lk4j4l

.Lk4j1:
        cmpq    %rsi, %rbx
        jge     .Lk4adv
.Lk4j1l:
        vmovsd  (%r11,%rbx,8), %xmm0
        vmulsd  (%rax,%rbx,8), %xmm10, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  (%rcx,%rbx,8), %xmm11, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  (%r8,%rbx,8),  %xmm12, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  (%r10,%rbx,8), %xmm13, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rbx,8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jl      .Lk4j1l

.Lk4adv:
        leaq    (%r10,%r12), %rax           /* b0 += 4 rows */
        addq    $32, %r14                   /* ap += 4 */
        jmp     .Lk4chk

/* ---------- remaining single k iterations ---------- */
.Lk1chk:
        cmpq    %rdx, %r14
        jae     .Linext
.Lk1:
        vbroadcastsd (%r14), %ymm10
        vmulpd  %ymm15, %ymm10, %ymm10      /* alpha*A[i][k] */

        xorq    %rbx, %rbx
        movq    %rsi, %rbp
        andq    $-16, %rbp
        jz      .Lk1j4
.Lk1j16:
        vmovupd (%r11,%rbx,8),   %ymm0
        vmovupd 32(%r11,%rbx,8), %ymm1
        vmovupd 64(%r11,%rbx,8), %ymm2
        vmovupd 96(%r11,%rbx,8), %ymm3
        vmulpd  (%rax,%rbx,8),   %ymm10, %ymm4
        vmulpd  32(%rax,%rbx,8), %ymm10, %ymm5
        vmulpd  64(%rax,%rbx,8), %ymm10, %ymm6
        vmulpd  96(%rax,%rbx,8), %ymm10, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        vmovupd %ymm0, (%r11,%rbx,8)
        vmovupd %ymm1, 32(%r11,%rbx,8)
        vmovupd %ymm2, 64(%r11,%rbx,8)
        vmovupd %ymm3, 96(%r11,%rbx,8)
        addq    $16, %rbx
        cmpq    %rbp, %rbx
        jb      .Lk1j16

.Lk1j4:
        leaq    4(%rbx), %rbp
        cmpq    %rsi, %rbp
        jg      .Lk1j1
.Lk1j4l:
        vmovupd (%r11,%rbx,8), %ymm0
        vmulpd  (%rax,%rbx,8), %ymm10, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rbx,8)
        movq    %rbp, %rbx
        leaq    4(%rbx), %rbp
        cmpq    %rsi, %rbp
        jle     .Lk1j4l

.Lk1j1:
        cmpq    %rsi, %rbx
        jge     .Lk1adv
.Lk1j1l:
        vmovsd  (%r11,%rbx,8), %xmm0
        vmulsd  (%rax,%rbx,8), %xmm10, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rbx,8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jl      .Lk1j1l

.Lk1adv:
        addq    %r12, %rax                  /* next B row */
        addq    $8, %r14                    /* next A element */
        cmpq    %rdx, %r14
        jb      .Lk1

/* ---- next i ---- */
.Linext:
        movq    %rdx, %r14                  /* ap = Aend = start of next A row */
        addq    %r12, %r11                  /* Crow += nj*8 */
        cmpq    %rdi, %r11
        jb      .Li

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
