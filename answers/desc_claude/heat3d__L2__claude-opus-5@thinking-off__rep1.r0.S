/* heat3d: 3-D explicit heat-equation stencil (PolyBench style)
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Element (i,j,k) of an n x n x n array lives at index (i*n + j)*n + k.
 * Each time step performs:
 *     B = A + 0.125*(D_i A + D_j A + D_k A)      (interior only)
 *     A = B + 0.125*(D_i B + D_j B + D_k B)      (interior only)
 *
 * x86-64 System V, AT&T syntax, SSE2/AVX/AVX2 only (no AVX-512, no FMA).
 */

    .text

/* -------------------------------------------------------------------------
 * SWEEP src, dst : one half time step, reading \src, writing \dst.
 *
 * Register usage (inside the sweep)
 *   %r14 = n                 %rbp = n-1
 *   %r13 = n*8   (row stride, bytes)
 *   %r15 = n*n*8 (plane stride, bytes)
 *   %ymm13 = { 0.125 x4 }
 *   %rsi = i   %rdi = j   %r11 = remaining k count
 *   %rax = &src(i,j,k)      %r10 = &dst(i,j,k)
 *   %rcx = &src(i,j-1,k)    %rdx = &src(i,j+1,k)
 *   %r8  = &src(i-1,j,k)    %r9  = &src(i+1,j,k)
 * k-1 / k+1 are reached as -8(%rax) / 8(%rax).
 * ------------------------------------------------------------------------- */
.macro SWEEP src, dst
    movq    $1, %rsi                    /* i = 1 */
.Lisweep\@:
    cmpq    %rbp, %rsi                  /* i < n-1 ? */
    jge     .Liend\@

    movq    $1, %rdi                    /* j = 1 */
.Ljsweep\@:
    cmpq    %rbp, %rdi                  /* j < n-1 ? */
    jge     .Ljend\@

    /* byte offset of element (i,j,0) */
    movq    %rsi, %rax
    imulq   %r14, %rax                  /* i*n */
    addq    %rdi, %rax                  /* i*n + j */
    imulq   %r14, %rax                  /* (i*n + j)*n */
    shlq    $3, %rax                    /* *8 */

    leaq    8(\dst,%rax), %r10          /* dst(i,j,1)   */
    addq    \src, %rax
    addq    $8, %rax                    /* src(i,j,1)   */
    movq    %rax, %rcx
    subq    %r13, %rcx                  /* src(i,j-1,1) */
    movq    %rax, %rdx
    addq    %r13, %rdx                  /* src(i,j+1,1) */
    movq    %rax, %r8
    subq    %r15, %r8                   /* src(i-1,j,1) */
    movq    %rax, %r9
    addq    %r15, %r9                   /* src(i+1,j,1) */

    movq    %r14, %r11
    subq    $2, %r11                    /* number of interior k's */

    /* ---- 4-wide vector loop over k ---- */
.Lkvec\@:
    cmpq    $4, %r11
    jl      .Lktail\@

    vmovupd (%rax), %ymm0               /* c                  */
    vaddpd  %ymm0, %ymm0, %ymm1         /* 2*c                */

    vmovupd (%r9), %ymm2                /* A[i+1][j][k]       */
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r8), %ymm2, %ymm2         /* + A[i-1][j][k]     */
    vmulpd  %ymm13, %ymm2, %ymm2        /* * 0.125            */

    vmovupd (%rdx), %ymm3               /* A[i][j+1][k]       */
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rcx), %ymm3, %ymm3        /* + A[i][j-1][k]     */
    vmulpd  %ymm13, %ymm3, %ymm3

    vmovupd 8(%rax), %ymm4              /* A[i][j][k+1]       */
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax), %ymm4, %ymm4      /* + A[i][j][k-1]     */
    vmulpd  %ymm13, %ymm4, %ymm4

    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)

    addq    $32, %rax
    addq    $32, %rcx
    addq    $32, %rdx
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    subq    $4, %r11
    jmp     .Lkvec\@

    /* ---- scalar remainder (0..3 elements) ---- */
.Lktail\@:
    testq   %r11, %r11
    jz      .Lkend\@

    vmovsd  (%rax), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    vmovsd  (%r9), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r8), %xmm2, %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2

    vmovsd  (%rdx), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rcx), %xmm3, %xmm3
    vmulsd  %xmm13, %xmm3, %xmm3

    vmovsd  8(%rax), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax), %xmm4, %xmm4
    vmulsd  %xmm13, %xmm4, %xmm4

    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10)

    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    decq    %r11
    jmp     .Lktail\@

.Lkend\@:
    incq    %rdi
    jmp     .Ljsweep\@
.Ljend\@:
    incq    %rsi
    jmp     .Lisweep\@
.Liend\@:
.endm

/* ------------------------------------------------------------------------- */
    .globl  heat3d
    .type   heat3d, @function
    .align  16
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp                   /* 0(%rsp): remaining time steps */

    movq    %rdi, (%rsp)                /* tsteps */
    movq    %rsi, %r14                  /* n      */
    movq    %rdx, %r12                  /* A      */
    movq    %rcx, %rbx                  /* B      */

    cmpq    $3, %r14                    /* no interior points if n < 3 */
    jl      .Lexit
    cmpq    $1, %rdi
    jl      .Lexit

    movq    %r14, %rbp
    decq    %rbp                        /* n-1 */
    movq    %r14, %r13
    shlq    $3, %r13                    /* n*8 */
    movq    %r14, %r15
    imulq   %r14, %r15
    shlq    $3, %r15                    /* n*n*8 */

    vbroadcastsd .Lconst_eighth(%rip), %ymm13

.Ltimeloop:
    SWEEP   %r12, %rbx                  /* A -> B */
    SWEEP   %rbx, %r12                  /* B -> A */
    decq    (%rsp)
    jnz     .Ltimeloop

.Lexit:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align  8
.Lconst_eighth:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
