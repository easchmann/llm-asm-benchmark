/* call-id: 854060
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 *   E(ni x nj) = A(ni x nk) * B(nk x nj)
 *   F(nj x nl) = C(nj x nm) * D(nm x nl)
 *   G(ni x nl) = E(ni x nj) * F(nj x nl)
 *
 * x86-64 System V, AT&T syntax, AVX/AVX2 (no AVX-512, no FMA).
 */

        .section .rodata
        .align  32
maskdata:
        .quad   -1, -1, -1, -1
        .quad   0, 0, 0, 0

        .text

/* ---------------------------------------------------------------------------
 * KERNEL: C(M x N) = A(M x K) * B(K x N), row major.
 *
 * Parameters are read from the stack frame (rbp based):
 *   -48 : M        (rows of A / C)
 *   -56 : K        (cols of A / rows of B)
 *   -64 : N        (cols of B / C)
 *   -72 : A pointer
 *   -80 : B pointer
 *   -88 : C pointer
 * Scratch slots used:
 *   -96 : lda bytes (K*8)
 *  -104 : ldb bytes (N*8)   (== ldc)
 *  -160 : panel column byte offset
 *  -168 : columns left to process
 *  -176 : current panel width (columns)
 *
 * Register use inside the kernel:
 *   r15 = K          r14 = B base      r13 = rows left
 *   r12 = &A[i][0]   rbx = &C[i][0]
 *   r8  = lda        r9  = 3*lda       r10 = ldb (= ldc)
 *   rdx = column byte offset   r11 = columns left in panel
 *   rdi = A walker   rsi = B walker    rcx = k counter / scratch
 *   rax = scratch    ymm15 = tail mask
 * -------------------------------------------------------------------------*/
        .macro  KERNEL
        movq    -56(%rbp), %r15                 /* K */
        movq    %r15, %rax
        salq    $3, %rax
        movq    %rax, -96(%rbp)                 /* lda = K*8 */
        movq    -64(%rbp), %rax                 /* N */
        salq    $3, %rax
        movq    %rax, -104(%rbp)                /* ldb = ldc = N*8 */

        /* build tail mask for N mod 4 */
        movq    -64(%rbp), %rax
        andq    $3, %rax
        movq    $4, %rcx
        subq    %rax, %rcx                      /* 4 - (N&3) */
        leaq    maskdata(%rip), %rax
        vmovupd (%rax,%rcx,8), %ymm15

        movq    -80(%rbp), %r14                 /* B base */
        movq    -64(%rbp), %rax
        movq    %rax, -168(%rbp)                /* columns left */
        movq    $0, -160(%rbp)                  /* panel offset */

/* ---------------- column panel loop ---------------- */
.Lpanel\@:
        movq    -168(%rbp), %rax
        cmpq    $128, %rax
        jle     .Lpwok\@
        movq    $128, %rax
.Lpwok\@:
        movq    %rax, -176(%rbp)                /* panel width */

        movq    -72(%rbp), %r12                 /* A row ptr */
        movq    -88(%rbp), %rbx                 /* C row ptr */
        movq    -48(%rbp), %r13                 /* rows left */
        movq    -96(%rbp), %r8                  /* lda */
        leaq    (%r8,%r8,2), %r9                /* 3*lda */
        movq    -104(%rbp), %r10                /* ldb */

/* ---------------- 4 rows at a time ---------------- */
.Lrow4\@:
        cmpq    $4, %r13
        jl      .Lrow1\@
        movq    -160(%rbp), %rdx
        movq    -176(%rbp), %r11

        /* ---- 4 x 8 ---- */
.Lc8\@:
        cmpq    $8, %r11
        jl      .Lc4\@
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        movq    %r12, %rdi
        leaq    (%r14,%rdx), %rsi
        movq    %r15, %rcx
.Lk48\@:
        vmovupd (%rsi), %ymm8
        vmovupd 32(%rsi), %ymm9
        vbroadcastsd (%rdi), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vmulpd  %ymm9, %ymm10, %ymm12
        vaddpd  %ymm11, %ymm0, %ymm0
        vaddpd  %ymm12, %ymm1, %ymm1
        vbroadcastsd (%rdi,%r8), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vmulpd  %ymm9, %ymm10, %ymm12
        vaddpd  %ymm11, %ymm2, %ymm2
        vaddpd  %ymm12, %ymm3, %ymm3
        vbroadcastsd (%rdi,%r8,2), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vmulpd  %ymm9, %ymm10, %ymm12
        vaddpd  %ymm11, %ymm4, %ymm4
        vaddpd  %ymm12, %ymm5, %ymm5
        vbroadcastsd (%rdi,%r9), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vmulpd  %ymm9, %ymm10, %ymm12
        vaddpd  %ymm11, %ymm6, %ymm6
        vaddpd  %ymm12, %ymm7, %ymm7
        addq    $8, %rdi
        addq    %r10, %rsi
        decq    %rcx
        jnz     .Lk48\@
        leaq    (%rbx,%rdx), %rax
        leaq    (%r10,%r10,2), %rcx
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        vmovupd %ymm2, (%rax,%r10)
        vmovupd %ymm3, 32(%rax,%r10)
        vmovupd %ymm4, (%rax,%r10,2)
        vmovupd %ymm5, 32(%rax,%r10,2)
        vmovupd %ymm6, (%rax,%rcx)
        vmovupd %ymm7, 32(%rax,%rcx)
        addq    $64, %rdx
        subq    $8, %r11
        jmp     .Lc8\@

        /* ---- 4 x 4 ---- */
.Lc4\@:
        cmpq    $4, %r11
        jl      .Lcm\@
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %r12, %rdi
        leaq    (%r14,%rdx), %rsi
        movq    %r15, %rcx
.Lk44\@:
        vmovupd (%rsi), %ymm8
        vbroadcastsd (%rdi), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        vbroadcastsd (%rdi,%r8), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm1, %ymm1
        vbroadcastsd (%rdi,%r8,2), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vbroadcastsd (%rdi,%r9), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        addq    $8, %rdi
        addq    %r10, %rsi
        decq    %rcx
        jnz     .Lk44\@
        leaq    (%rbx,%rdx), %rax
        leaq    (%r10,%r10,2), %rcx
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, (%rax,%r10)
        vmovupd %ymm2, (%rax,%r10,2)
        vmovupd %ymm3, (%rax,%rcx)
        addq    $32, %rdx
        subq    $4, %r11

        /* ---- 4 x (1..3) masked ---- */
.Lcm\@:
        testq   %r11, %r11
        jz      .Lrdone4\@
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %r12, %rdi
        leaq    (%r14,%rdx), %rsi
        movq    %r15, %rcx
.Lk4m\@:
        vmaskmovpd (%rsi), %ymm15, %ymm8
        vbroadcastsd (%rdi), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        vbroadcastsd (%rdi,%r8), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm1, %ymm1
        vbroadcastsd (%rdi,%r8,2), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vbroadcastsd (%rdi,%r9), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        addq    $8, %rdi
        addq    %r10, %rsi
        decq    %rcx
        jnz     .Lk4m\@
        leaq    (%rbx,%rdx), %rax
        leaq    (%r10,%r10,2), %rcx
        vmaskmovpd %ymm0, %ymm15, (%rax)
        vmaskmovpd %ymm1, %ymm15, (%rax,%r10)
        vmaskmovpd %ymm2, %ymm15, (%rax,%r10,2)
        vmaskmovpd %ymm3, %ymm15, (%rax,%rcx)

.Lrdone4\@:
        leaq    (%r12,%r8,4), %r12
        leaq    (%rbx,%r10,4), %rbx
        subq    $4, %r13
        jmp     .Lrow4\@

/* ---------------- leftover rows, one at a time ---------------- */
.Lrow1\@:
        testq   %r13, %r13
        jz      .Lpadv\@
        movq    -160(%rbp), %rdx
        movq    -176(%rbp), %r11

        /* ---- 1 x 8 ---- */
.Ls8\@:
        cmpq    $8, %r11
        jl      .Ls4\@
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %r12, %rdi
        leaq    (%r14,%rdx), %rsi
        movq    %r15, %rcx
.Lk18\@:
        vbroadcastsd (%rdi), %ymm10
        vmovupd (%rsi), %ymm8
        vmovupd 32(%rsi), %ymm9
        vmulpd  %ymm8, %ymm10, %ymm11
        vmulpd  %ymm9, %ymm10, %ymm12
        vaddpd  %ymm11, %ymm0, %ymm0
        vaddpd  %ymm12, %ymm1, %ymm1
        addq    $8, %rdi
        addq    %r10, %rsi
        decq    %rcx
        jnz     .Lk18\@
        leaq    (%rbx,%rdx), %rax
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        addq    $64, %rdx
        subq    $8, %r11
        jmp     .Ls8\@

        /* ---- 1 x 4 ---- */
.Ls4\@:
        cmpq    $4, %r11
        jl      .Lsm\@
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r12, %rdi
        leaq    (%r14,%rdx), %rsi
        movq    %r15, %rcx
.Lk14\@:
        vbroadcastsd (%rdi), %ymm10
        vmovupd (%rsi), %ymm8
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        addq    $8, %rdi
        addq    %r10, %rsi
        decq    %rcx
        jnz     .Lk14\@
        leaq    (%rbx,%rdx), %rax
        vmovupd %ymm0, (%rax)
        addq    $32, %rdx
        subq    $4, %r11

        /* ---- 1 x (1..3) masked ---- */
.Lsm\@:
        testq   %r11, %r11
        jz      .Lrdone1\@
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r12, %rdi
        leaq    (%r14,%rdx), %rsi
        movq    %r15, %rcx
.Lk1m\@:
        vbroadcastsd (%rdi), %ymm10
        vmaskmovpd (%rsi), %ymm15, %ymm8
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        addq    $8, %rdi
        addq    %r10, %rsi
        decq    %rcx
        jnz     .Lk1m\@
        leaq    (%rbx,%rdx), %rax
        vmaskmovpd %ymm0, %ymm15, (%rax)

.Lrdone1\@:
        addq    %r8, %r12
        addq    %r10, %rbx
        decq    %r13
        jmp     .Lrow1\@

/* ---------------- next column panel ---------------- */
.Lpadv\@:
        movq    -176(%rbp), %rax
        movq    %rax, %rcx
        salq    $3, %rcx
        addq    %rcx, -160(%rbp)
        subq    %rax, -168(%rbp)
        jnz     .Lpanel\@
        .endm

/* ------------------------------------------------------------------ */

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
        subq    $136, %rsp

        /* stack args: 16=A 24=B 32=F 40=C 48=D 56=G */
        movq    %rdi, -112(%rbp)                /* ni */
        movq    %rsi, -120(%rbp)                /* nj */
        movq    %rdx, -128(%rbp)                /* nk */
        movq    %rcx, -136(%rbp)                /* nl */
        movq    %r8,  -144(%rbp)                /* nm */
        movq    %r9,  -152(%rbp)                /* E  */

        /* ---- E = A * B : M=ni K=nk N=nj ---- */
        movq    %rdi, -48(%rbp)
        movq    %rdx, -56(%rbp)
        movq    %rsi, -64(%rbp)
        movq    16(%rbp), %rax
        movq    %rax, -72(%rbp)                 /* A */
        movq    24(%rbp), %rax
        movq    %rax, -80(%rbp)                 /* B */
        movq    %r9, -88(%rbp)                  /* E */
        KERNEL

        /* ---- F = C * D : M=nj K=nm N=nl ---- */
        movq    -120(%rbp), %rax
        movq    %rax, -48(%rbp)
        movq    -144(%rbp), %rax
        movq    %rax, -56(%rbp)
        movq    -136(%rbp), %rax
        movq    %rax, -64(%rbp)
        movq    40(%rbp), %rax
        movq    %rax, -72(%rbp)                 /* C */
        movq    48(%rbp), %rax
        movq    %rax, -80(%rbp)                 /* D */
        movq    32(%rbp), %rax
        movq    %rax, -88(%rbp)                 /* F */
        KERNEL

        /* ---- G = E * F : M=ni K=nj N=nl ---- */
        movq    -112(%rbp), %rax
        movq    %rax, -48(%rbp)
        movq    -120(%rbp), %rax
        movq    %rax, -56(%rbp)
        movq    -136(%rbp), %rax
        movq    %rax, -64(%rbp)
        movq    -152(%rbp), %rax
        movq    %rax, -72(%rbp)                 /* E */
        movq    32(%rbp), %rax
        movq    %rax, -80(%rbp)                 /* F */
        movq    56(%rbp), %rax
        movq    %rax, -88(%rbp)                 /* G */
        KERNEL

        vzeroupper
        addq    $136, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
