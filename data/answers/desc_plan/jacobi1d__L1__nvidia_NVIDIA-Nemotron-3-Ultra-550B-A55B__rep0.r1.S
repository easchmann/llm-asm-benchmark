.section .rodata
.align 8
one_third:
    .double 0.33333333333333331

.section .text
.code64
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* Register assignment (System V AMD64 ABI):
       RDI = tsteps, RSI = n, RDX = A, RCX = B
       All used registers are caller‑saved. */
    movq    %rdi, %r11            /* r11 = tsteps (outer loop counter) */
    movq    %rsi, %r10            /* r10 = n */
    subq    $2, %r10              /* r10 = limit = n-2 (last updated index) */
    movq    %rdx, %r8             /* r8  = base pointer of A */
    movq    %rcx, %r9             /* r9  = base pointer of B */
    vbroadcastsd one_third(%rip), %ymm3   /* ymm3 = 1/3 in all four lanes */

    testq   %r11, %r11
    jz      .Lend                 /* tsteps >= 1 per spec, but be safe */

.Louter_loop:
    /* ---------- First stencil: B[i] = (A[i-1]+A[i]+A[i+1])/3 ---------- */
    /* Vectorized part (4 doubles per iteration, AVX2) */
    movq    $1, %rax              /* i = 1 */
    movq    %r10, %rcx
    subq    $3, %rcx              /* max i for a full vector = limit-3 */
    jle     .Lvec_done1           /* skip vector loop if limit < 4 */

.Lvec_loop1:
    vmovupd -8(%r8,%rax,8), %ymm0     /* A[i-1 .. i+2] */
    vmovupd (%r8,%rax,8), %ymm1       /* A[i   .. i+3] */
    vmovupd 8(%r8,%rax,8), %ymm2      /* A[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0       /* multiply by 1/3 */
    vmovupd %ymm0, (%r9,%rax,8)       /* store to B[i .. i+3] */
    addq    $4, %rax
    cmpq    %rcx, %rax
    jle     .Lvec_loop1

.Lvec_done1:
    /* Scalar remainder (1–3 elements) */
    movq    %r10, %rcx                /* limit */
    cmpq    %rcx, %rax
    jg      .Lrem_done1

.Lrem_loop1:
    movsd   -8(%r8,%rax,8), %xmm0     /* A[i-1] */
    movsd   (%r8,%rax,8), %xmm1       /* A[i]   */
    addsd   %xmm1, %xmm0
    movsd   8(%r8,%rax,8), %xmm1      /* A[i+1] */
    addsd   %xmm1, %xmm0
    vmulsd  one_third(%rip), %xmm0, %xmm0  /* multiply by 1/3 */
    movsd   %xmm0, (%r9,%rax,8)       /* B[i] */
    incq    %rax
    cmpq    %rcx, %rax
    jle     .Lrem_loop1

.Lrem_done1:
    /* ---------- Second stencil: A[i] = (B[i-1]+B[i]+B[i+1])/3 ---------- */
    /* Vectorized part */
    movq    $1, %rax
    movq    %r10, %rcx
    subq    $3, %rcx
    jle     .Lvec_done2

.Lvec_loop2:
    vmovupd -8(%r9,%rax,8), %ymm0     /* B[i-1 .. i+2] */
    vmovupd (%r9,%rax,8), %ymm1       /* B[i   .. i+3] */
    vmovupd 8(%r9,%rax,8), %ymm2      /* B[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)       /* store to A[i .. i+3] */
    addq    $4, %rax
    cmpq    %rcx, %rax
    jle     .Lvec_loop2

.Lvec_done2:
    /* Scalar remainder */
    movq    %r10, %rcx
    cmpq    %rcx, %rax
    jg      .Lrem_done2

.Lrem_loop2:
    movsd   -8(%r9,%rax,8), %xmm0     /* B[i-1] */
    movsd   (%r9,%rax,8), %xmm1       /* B[i]   */
    addsd   %xmm1, %xmm0
    movsd   8(%r9,%rax,8), %xmm1      /* B[i+1] */
    addsd   %xmm1, %xmm0
    vmulsd  one_third(%rip), %xmm0, %xmm0
    movsd   %xmm0, (%r8,%rax,8)       /* A[i] */
    incq    %rax
    cmpq    %rcx, %rax
    jle     .Lrem_loop2

.Lrem_done2:
    decq    %r11
    jnz     .Louter_loop

.Lend:
    ret
.size jacobi1d, .-jacobi1d
