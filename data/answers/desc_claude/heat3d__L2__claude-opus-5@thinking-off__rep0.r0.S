/* heat3d: 3-D heat equation stencil (PolyBench heat-3d), AVX, x86-64 SysV
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Element (i,j,k) lives at ((i*n + j)*n + k) doubles from the base.
 * Only interior points 1 <= i,j,k <= n-2 are written.
 *
 * Each time step:
 *    B = A + 0.125*(D_i A + D_j A + D_k A)
 *    A = B + 0.125*(D_i B + D_j B + D_k B)
 *
 * Expression order per point (matches the straightforward C form):
 *    t = 0.125*(ip - 2c + im)
 *    t = t + 0.125*(jp - 2c + jm)
 *    t = t + 0.125*(kp - 2c + km)
 *    out = t + c
 *
 * Vectorized over k with 256-bit unaligned loads/stores; scalar remainder.
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

/* ---- stack frame layout (relative to %rbp) ----
 *  -8   : tsteps remaining
 *  -16  : n
 *  -24  : jstride bytes (n*8)
 *  -32  : istride bytes (n*n*8)
 *  -40  : inner  (n-2)      elements per k-row
 *  -48  : nvec   (inner & ~3)
 *  -56  : ntail  (inner - nvec)
 *  -64  : A base
 *  -72  : B base
 *  -80  : saved i counter
 *  -88  : saved src i-plane ptr
 *  -96  : saved dst i-plane ptr
 */

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $112, %rsp

    cmpq    $3, %rsi
    jl      .Lexit                  /* n < 3: no interior points */
    testq   %rdi, %rdi
    jle     .Lexit                  /* defensive: tsteps <= 0 */

    movq    %rdi, -8(%rbp)          /* tsteps */
    movq    %rsi, -16(%rbp)         /* n */
    movq    %rdx, -64(%rbp)         /* A */
    movq    %rcx, -72(%rbp)         /* B */

    /* jstride = n*8 */
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, -24(%rbp)

    /* istride = n*n*8 */
    movq    %rsi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %rax, -32(%rbp)

    /* inner = n-2, nvec = inner & ~3, ntail = inner - nvec */
    movq    %rsi, %rax
    subq    $2, %rax
    movq    %rax, -40(%rbp)
    movq    %rax, %rdx
    andq    $-4, %rdx
    movq    %rdx, -48(%rbp)
    subq    %rdx, %rax
    movq    %rax, -56(%rbp)

    /* constants: ymm14 = 0.125, ymm15 = 2.0 */
    vbroadcastsd .Lc_eighth(%rip), %ymm14
    vbroadcastsd .Lc_two(%rip), %ymm15

/* =================== time loop =================== */
.Ltime_loop:

    /* ---- half step 1: A -> B ---- */
    movq    -64(%rbp), %r12         /* src = A */
    movq    -72(%rbp), %r13         /* dst = B */
    movq    $0, %rbx                /* phase tag 0 */
    jmp     .Lsweep

.Lafter_phase0:
    /* ---- half step 2: B -> A ---- */
    movq    -72(%rbp), %r12         /* src = B */
    movq    -64(%rbp), %r13         /* dst = A */
    movq    $1, %rbx                /* phase tag 1 */
    jmp     .Lsweep

.Lafter_phase1:
    decq    -8(%rbp)
    jnz     .Ltime_loop
    jmp     .Lexit

/* =================== one sweep: dst <- stencil(src) ===================
 * r12 = src base, r13 = dst base, rbx = phase tag (0 or 1)
 * uses: r8=jstride, r9=istride, r14/r15 plane ptrs, r10/r11 row ptrs,
 *       rcx/rdx/rsi/rdi/rax scratch, ymm0-ymm7
 */
.Lsweep:
    movq    -24(%rbp), %r8          /* jstride */
    movq    -32(%rbp), %r9          /* istride */

    /* i = 1 .. n-2 */
    movq    -16(%rbp), %rcx
    subq    $2, %rcx                /* i iteration count */
    movq    %rcx, -80(%rbp)

    leaq    (%r12,%r9), %r14        /* src plane i=1 */
    leaq    (%r13,%r9), %r15        /* dst plane i=1 */

.Li_loop:
    movq    %r14, -88(%rbp)
    movq    %r15, -96(%rbp)

    /* j = 1 .. n-2 */
    movq    -16(%rbp), %rcx
    subq    $2, %rcx
    movq    %rcx, %r10              /* j counter in r10 */

    leaq    (%r14,%r8), %r11        /* src row &src(i,1,0) */
    leaq    (%r15,%r8), %r14        /* dst row &dst(i,1,0)  (reuse r14) */

.Lj_loop:
    xorq    %rax, %rax              /* byte offset of k relative to k=1 */

    movq    -48(%rbp), %rcx         /* nvec */
    testq   %rcx, %rcx
    jz      .Lk_tail

/* ------- vector k loop: 4 doubles per iteration ------- */
.Lk_vec:
    leaq    8(%r11,%rax), %rsi      /* &src(i,j,k) */

    vmovupd (%rsi), %ymm0                   /* c  */
    vmulpd  %ymm15, %ymm0, %ymm3            /* 2c */

    vmovupd (%rsi,%r9), %ymm2               /* i+1 */
    movq    %rsi, %rdi
    subq    %r9, %rdi
    vmovupd (%rdi), %ymm1                   /* i-1 */
    vaddpd  %ymm1, %ymm2, %ymm2
    vsubpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2            /* term_i */

    vmovupd (%rsi,%r8), %ymm5               /* j+1 */
    movq    %rsi, %rdi
    subq    %r8, %rdi
    vmovupd (%rdi), %ymm4                   /* j-1 */
    vaddpd  %ymm4, %ymm5, %ymm5
    vsubpd  %ymm3, %ymm5, %ymm5
    vmulpd  %ymm14, %ymm5, %ymm5            /* term_j */
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd 8(%rsi), %ymm7                  /* k+1 */
    vmovupd -8(%rsi), %ymm6                 /* k-1 */
    vaddpd  %ymm6, %ymm7, %ymm7
    vsubpd  %ymm3, %ymm7, %ymm7
    vmulpd  %ymm14, %ymm7, %ymm7            /* term_k */
    vaddpd  %ymm7, %ymm2, %ymm2

    vaddpd  %ymm0, %ymm2, %ymm2             /* + c */

    leaq    8(%r14,%rax), %rdi              /* &dst(i,j,k) */
    vmovupd %ymm2, (%rdi)

    addq    $32, %rax
    subq    $4, %rcx
    jnz     .Lk_vec

/* ------- scalar remainder over k ------- */
.Lk_tail:
    movq    -56(%rbp), %rcx         /* ntail */
    testq   %rcx, %rcx
    jz      .Lk_end

.Lk_scalar:
    leaq    8(%r11,%rax), %rsi

    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm3

    vmovsd  (%rsi,%r9), %xmm2
    movq    %rsi, %rdi
    subq    %r9, %rdi
    vmovsd  (%rdi), %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vsubsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2

    vmovsd  (%rsi,%r8), %xmm5
    movq    %rsi, %rdi
    subq    %r8, %rdi
    vmovsd  (%rdi), %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    vsubsd  %xmm3, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  8(%rsi), %xmm7
    vmovsd  -8(%rsi), %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7
    vsubsd  %xmm3, %xmm7, %xmm7
    vmulsd  %xmm14, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2

    vaddsd  %xmm0, %xmm2, %xmm2

    leaq    8(%r14,%rax), %rdi
    vmovsd  %xmm2, (%rdi)

    addq    $8, %rax
    decq    %rcx
    jnz     .Lk_scalar

.Lk_end:
    addq    %r8, %r11               /* next j: src row */
    addq    %r8, %r14               /* next j: dst row */
    decq    %r10
    jnz     .Lj_loop

    /* next i */
    movq    -88(%rbp), %r14
    movq    -96(%rbp), %r15
    addq    %r9, %r14
    addq    %r9, %r15
    decq    -80(%rbp)
    jnz     .Li_loop

    /* dispatch back to the half-step that invoked the sweep */
    testq   %rbx, %rbx
    jz      .Lafter_phase0
    jmp     .Lafter_phase1

.Lexit:
    vzeroupper
    addq    $112, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   heat3d, .-heat3d

    .section .rodata
    .align  8
.Lc_eighth:
    .double 0.125
.Lc_two:
    .double 2.0

    .section .note.GNU-stack,"",@progbits
