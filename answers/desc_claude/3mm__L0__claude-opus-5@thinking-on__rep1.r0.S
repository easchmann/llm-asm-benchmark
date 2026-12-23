/* 
 * mm3: triple matrix multiplication
 *
 *   E = A*B   (ni x nj = ni x nk * nk x nj)
 *   F = C*D   (nj x nl = nj x nm * nm x nl)
 *   G = E*F   (ni x nl = ni x nj * nj x nl)
 *
 * All matrices row-major, leading dimension == number of columns.
 *
 * The generic kernel below computes  C(MxN) = A(MxK) * B(KxN)  with
 * cache blocking over the N and K dimensions and a 4x8 register-blocked
 * micro kernel (separate vmulpd/vaddpd, i.e. no FMA contraction, so the
 * results match the plain C reference code operation-for-operation).
 *
 * x86-64 System V, AVX/AVX2 (no AVX-512), GNU as / AT&T syntax.
 */

    .text

/* ------------------------------------------------------------------ *
 *  MATMUL macro
 *
 *  entry:  %rdi = M      rows of C / rows of A
 *          %rsi = N      cols of C / cols of B
 *          %rdx = K      cols of A / rows of B
 *          %rcx = C base pointer (output)
 *          %r8  = A base pointer
 *          %r9  = B base pointer
 *
 *  clobbers: rax,rbx,rcx,rdx,rsi,rdi,r8-r15, ymm0-ymm15
 *
 *  scratch stack slots used (relative to %rbp):
 *     -112 Abase   -120 Cbase   -128 CP0    -136 jend
 *     -144 jp      -152 kp      -160 kend   -168 kcnt
 *     -176 BP0     -184 AP0     -192 Bbase
 * ------------------------------------------------------------------ */
.macro MATMUL
    testq   %rdi, %rdi
    jle     .Lend_\@
    testq   %rsi, %rsi
    jle     .Lend_\@

    movq    %r8,  -112(%rbp)            /* A base */
    movq    %rcx, -120(%rbp)            /* C base */
    movq    %r9,  -192(%rbp)            /* B base */

    /* ---- C[0 .. M*N-1] = 0.0 ---- */
    movq    %rdi, %rax
    imulq   %rsi, %rax                  /* total elements */
    movq    %rcx, %rbx
    vxorpd  %xmm0, %xmm0, %xmm0
.Lz1_\@:
    cmpq    $4, %rax
    jl      .Lz2_\@
    vmovupd %ymm0, (%rbx)
    addq    $32, %rbx
    subq    $4, %rax
    jmp     .Lz1_\@
.Lz2_\@:
    testq   %rax, %rax
    jle     .Lz3_\@
.Lz4_\@:
    vmovsd  %xmm0, (%rbx)
    addq    $8, %rbx
    decq    %rax
    jne     .Lz4_\@
.Lz3_\@:
    testq   %rdx, %rdx
    jle     .Lend_\@                    /* K <= 0 : result is all zeros */

    movq    %rsi, %r14
    shlq    $3, %r14                    /* ldb = ldc = N*8 bytes */
    movq    %rdx, %r13
    shlq    $3, %r13                    /* lda = K*8 bytes       */
    leaq    (%r13,%r13,2), %r12         /* 3*lda */
    leaq    (%r14,%r14,2), %r9          /* 3*ldc */

    movq    $0, -144(%rbp)              /* jp = 0 */

/* =================== panel loop over columns (JB = 128) ========== */
.Lpanel_\@:
    movq    -144(%rbp), %rax            /* jp */
    leaq    128(%rax), %rbx
    cmpq    %rsi, %rbx
    jle     .Lp1_\@
    movq    %rsi, %rbx
.Lp1_\@:
    movq    %rbx, -136(%rbp)            /* jend = min(jp+128, N) */
    movq    -120(%rbp), %rbx
    leaq    (%rbx,%rax,8), %rbx
    movq    %rbx, -128(%rbp)            /* CP0 = C + jp */

    movq    $0, -152(%rbp)              /* kp = 0 */

/* =================== block loop over k (KB = 256) ================ */
.Lkblk_\@:
    movq    -152(%rbp), %rax            /* kp */
    leaq    256(%rax), %rbx
    cmpq    %rdx, %rbx
    jle     .Lkm_\@
    movq    %rdx, %rbx
.Lkm_\@:
    movq    %rbx, -160(%rbp)            /* kend = min(kp+256, K) */
    subq    %rax, %rbx
    movq    %rbx, -168(%rbp)            /* kcnt = kend - kp */
    movq    -112(%rbp), %rbx
    leaq    (%rbx,%rax,8), %rbx
    movq    %rbx, -184(%rbp)            /* AP0 = A + kp */
    imulq   %r14, %rax
    addq    -192(%rbp), %rax
    movq    %rax, -176(%rbp)            /* BP0 = B + kp*ldb */

    xorq    %r10, %r10                  /* i = 0 */

/* =================== 4-row blocks ================================ */
.Lirow4_\@:
    leaq    4(%r10), %rax
    cmpq    %rdi, %rax
    jg      .Lirow1_\@

    movq    %r10, %rax
    imulq   %r14, %rax
    addq    -128(%rbp), %rax
    movq    %rax, %rcx                  /* cptr = CP0 + i*ldc */
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    -184(%rbp), %rax
    movq    %rax, %r8                   /* aptr = AP0 + i*lda */
    movq    -144(%rbp), %r11            /* j = jp */

/* ---------------- 4 x 8 micro kernel ---------------- */
.Lj8_\@:
    leaq    8(%r11), %rax
    cmpq    -136(%rbp), %rax
    jg      .Lj4_\@

    vmovupd (%rcx), %ymm0
    vmovupd 32(%rcx), %ymm1
    vmovupd (%rcx,%r14), %ymm2
    vmovupd 32(%rcx,%r14), %ymm3
    vmovupd (%rcx,%r14,2), %ymm4
    vmovupd 32(%rcx,%r14,2), %ymm5
    vmovupd (%rcx,%r9), %ymm6
    vmovupd 32(%rcx,%r9), %ymm7

    movq    %r8, %rbx                   /* A walk */
    movq    -176(%rbp), %rax
    leaq    (%rax,%r11,8), %rax         /* B walk = BP0 + j */
    movq    -168(%rbp), %r15            /* k count */
.Lk8_\@:
    vmovupd (%rax), %ymm8
    vmovupd 32(%rax), %ymm9
    vbroadcastsd (%rbx), %ymm10
    vbroadcastsd (%rbx,%r13), %ymm11
    vbroadcastsd (%rbx,%r13,2), %ymm12
    vbroadcastsd (%rbx,%r12), %ymm13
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
    addq    $8, %rbx
    addq    %r14, %rax
    decq    %r15
    jne     .Lk8_\@

    vmovupd %ymm0, (%rcx)
    vmovupd %ymm1, 32(%rcx)
    vmovupd %ymm2, (%rcx,%r14)
    vmovupd %ymm3, 32(%rcx,%r14)
    vmovupd %ymm4, (%rcx,%r14,2)
    vmovupd %ymm5, 32(%rcx,%r14,2)
    vmovupd %ymm6, (%rcx,%r9)
    vmovupd %ymm7, 32(%rcx,%r9)
    addq    $64, %rcx
    addq    $8, %r11
    jmp     .Lj8_\@

/* ---------------- 4 x 4 micro kernel ---------------- */
.Lj4_\@:
    leaq    4(%r11), %rax
    cmpq    -136(%rbp), %rax
    jg      .Lj1_\@

    vmovupd (%rcx), %ymm0
    vmovupd (%rcx,%r14), %ymm1
    vmovupd (%rcx,%r14,2), %ymm2
    vmovupd (%rcx,%r9), %ymm3

    movq    %r8, %rbx
    movq    -176(%rbp), %rax
    leaq    (%rax,%r11,8), %rax
    movq    -168(%rbp), %r15
.Lk4_\@:
    vmovupd (%rax), %ymm8
    vbroadcastsd (%rbx), %ymm10
    vbroadcastsd (%rbx,%r13), %ymm11
    vbroadcastsd (%rbx,%r13,2), %ymm12
    vbroadcastsd (%rbx,%r12), %ymm13
    vmulpd  %ymm8, %ymm10, %ymm14
    vaddpd  %ymm14, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm11, %ymm15
    vaddpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm12, %ymm14
    vaddpd  %ymm14, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm13, %ymm15
    vaddpd  %ymm15, %ymm3, %ymm3
    addq    $8, %rbx
    addq    %r14, %rax
    decq    %r15
    jne     .Lk4_\@

    vmovupd %ymm0, (%rcx)
    vmovupd %ymm1, (%rcx,%r14)
    vmovupd %ymm2, (%rcx,%r14,2)
    vmovupd %ymm3, (%rcx,%r9)
    addq    $32, %rcx
    addq    $4, %r11
    jmp     .Lj4_\@

/* ---------------- 4 x 1 micro kernel ---------------- */
.Lj1_\@:
    cmpq    -136(%rbp), %r11
    jge     .Lnexti4_\@

    vmovsd  (%rcx), %xmm0
    vmovsd  (%rcx,%r14), %xmm1
    vmovsd  (%rcx,%r14,2), %xmm2
    vmovsd  (%rcx,%r9), %xmm3

    movq    %r8, %rbx
    movq    -176(%rbp), %rax
    leaq    (%rax,%r11,8), %rax
    movq    -168(%rbp), %r15
.Lk1s_\@:
    vmovsd  (%rax), %xmm8
    vmulsd  (%rbx), %xmm8, %xmm14
    vaddsd  %xmm14, %xmm0, %xmm0
    vmulsd  (%rbx,%r13), %xmm8, %xmm15
    vaddsd  %xmm15, %xmm1, %xmm1
    vmulsd  (%rbx,%r13,2), %xmm8, %xmm14
    vaddsd  %xmm14, %xmm2, %xmm2
    vmulsd  (%rbx,%r12), %xmm8, %xmm15
    vaddsd  %xmm15, %xmm3, %xmm3
    addq    $8, %rbx
    addq    %r14, %rax
    decq    %r15
    jne     .Lk1s_\@

    vmovsd  %xmm0, (%rcx)
    vmovsd  %xmm1, (%rcx,%r14)
    vmovsd  %xmm2, (%rcx,%r14,2)
    vmovsd  %xmm3, (%rcx,%r9)
    addq    $8, %rcx
    incq    %r11
    jmp     .Lj1_\@

.Lnexti4_\@:
    addq    $4, %r10
    jmp     .Lirow4_\@

/* =================== leftover rows (1 at a time) ================= */
.Lirow1_\@:
    cmpq    %rdi, %r10
    jge     .Lnextk_\@

    movq    %r10, %rax
    imulq   %r14, %rax
    addq    -128(%rbp), %rax
    movq    %rax, %rcx
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    -184(%rbp), %rax
    movq    %rax, %r8
    movq    -144(%rbp), %r11

.Lrj4_\@:
    leaq    4(%r11), %rax
    cmpq    -136(%rbp), %rax
    jg      .Lrj1_\@

    vmovupd (%rcx), %ymm0
    movq    %r8, %rbx
    movq    -176(%rbp), %rax
    leaq    (%rax,%r11,8), %rax
    movq    -168(%rbp), %r15
.Lrk4_\@:
    vbroadcastsd (%rbx), %ymm10
    vmulpd  (%rax), %ymm10, %ymm14
    vaddpd  %ymm14, %ymm0, %ymm0
    addq    $8, %rbx
    addq    %r14, %rax
    decq    %r15
    jne     .Lrk4_\@
    vmovupd %ymm0, (%rcx)
    addq    $32, %rcx
    addq    $4, %r11
    jmp     .Lrj4_\@

.Lrj1_\@:
    cmpq    -136(%rbp), %r11
    jge     .Lnexti1_\@

    vmovsd  (%rcx), %xmm0
    movq    %r8, %rbx
    movq    -176(%rbp), %rax
    leaq    (%rax,%r11,8), %rax
    movq    -168(%rbp), %r15
.Lrk1_\@:
    vmovsd  (%rbx), %xmm8
    vmulsd  (%rax), %xmm8, %xmm14
    vaddsd  %xmm14, %xmm0, %xmm0
    addq    $8, %rbx
    addq    %r14, %rax
    decq    %r15
    jne     .Lrk1_\@
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    incq    %r11
    jmp     .Lrj1_\@

.Lnexti1_\@:
    incq    %r10
    jmp     .Lirow1_\@

/* =================== advance blocks ============================== */
.Lnextk_\@:
    movq    -160(%rbp), %rax            /* kend */
    movq    %rax, -152(%rbp)            /* kp = kend */
    cmpq    %rdx, %rax
    jl      .Lkblk_\@

    movq    -136(%rbp), %rax            /* jend */
    movq    %rax, -144(%rbp)            /* jp = jend */
    cmpq    %rsi, %rax
    jl      .Lpanel_\@

.Lend_\@:
.endm

/* ------------------------------------------------------------------ *
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D, double *G)
 *
 *  rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 *  16(%rbp)=A 24(%rbp)=B 32(%rbp)=F 40(%rbp)=C 48(%rbp)=D 56(%rbp)=G
 * ------------------------------------------------------------------ */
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
    subq    $184, %rsp

    movq    %rdi, -48(%rbp)             /* ni */
    movq    %rsi, -56(%rbp)             /* nj */
    movq    %rdx, -64(%rbp)             /* nk */
    movq    %rcx, -72(%rbp)             /* nl */
    movq    %r8,  -80(%rbp)             /* nm */
    movq    %r9,  -88(%rbp)             /* E  */

    /* ---------------- E = A * B  (ni x nj) ---------------- */
    movq    -48(%rbp), %rdi             /* M = ni */
    movq    -56(%rbp), %rsi             /* N = nj */
    movq    -64(%rbp), %rdx             /* K = nk */
    movq    -88(%rbp), %rcx             /* C = E  */
    movq    16(%rbp),  %r8              /* A      */
    movq    24(%rbp),  %r9              /* B      */
    MATMUL

    /* ---------------- F = C * D  (nj x nl) ---------------- */
    movq    -56(%rbp), %rdi             /* M = nj */
    movq    -72(%rbp), %rsi             /* N = nl */
    movq    -80(%rbp), %rdx             /* K = nm */
    movq    32(%rbp),  %rcx             /* C = F  */
    movq    40(%rbp),  %r8              /* A = C  */
    movq    48(%rbp),  %r9              /* B = D  */
    MATMUL

    /* ---------------- G = E * F  (ni x nl) ---------------- */
    movq    -48(%rbp), %rdi             /* M = ni */
    movq    -72(%rbp), %rsi             /* N = nl */
    movq    -56(%rbp), %rdx             /* K = nj */
    movq    56(%rbp),  %rcx             /* C = G  */
    movq    -88(%rbp), %r8              /* A = E  */
    movq    32(%rbp),  %r9              /* B = F  */
    MATMUL

    vzeroupper
    addq    $184, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
