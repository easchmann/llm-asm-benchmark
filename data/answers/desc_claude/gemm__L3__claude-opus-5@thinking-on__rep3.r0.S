/* gemm: C = beta*C + alpha*A*B
 *   A: ni x nk, B: nk x nj, C: ni x nj   (all row-major)
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *   rdi = ni, rsi = nj, rdx = nk,
 *   xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * x86-64 System V, AT&T syntax, SSE2/AVX/AVX2 only (no AVX-512, no FMA).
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

/* ------------------------------------------------------------------ */
/* Phase 1:  C[*] *= beta        (ni*nj contiguous elements)           */
/* ------------------------------------------------------------------ */
    movq    %rdi, %rax
    imulq   %rsi, %rax              /* total = ni*nj                   */
    vbroadcastsd %xmm1, %ymm1       /* ymm1 = {beta,beta,beta,beta}    */
    xorq    %r10, %r10              /* index                           */
    movq    %rax, %r11
    andq    $-4, %r11               /* vectorizable count              */
.Lscale_v:
    cmpq    %r11, %r10
    jae     .Lscale_t
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rcx,%r10,8)
    addq    $4, %r10
    jmp     .Lscale_v
.Lscale_t:
    cmpq    %rax, %r10
    jae     .Lscale_done
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%rcx,%r10,8)
    addq    $1, %r10
    jmp     .Lscale_t
.Lscale_done:

/* ------------------------------------------------------------------ */
/* Phase 2:  C += alpha * A * B   (i,k,j order, j vectorized)          */
/* ------------------------------------------------------------------ */
    movq    %rdi, %r12              /* r12 = i counter (ni)            */

    movq    %rsi, %rbx
    shlq    $3, %rbx                /* rbx = nj*8  (C and B row bytes) */
    movq    %rdx, %rbp
    shlq    $3, %rbp                /* rbp = nk*8  (A row bytes)       */

    movq    %rsi, %r14
    andq    $-8, %r14               /* r14 = nj rounded down to 8      */
    movq    %rsi, %rdi
    andq    $-4, %rdi               /* rdi = nj rounded down to 4      */

.Li_loop:
    movq    %rdx, %r13              /* k remaining                     */
    movq    %r9,  %r11              /* B row pointer (row k)           */
    movq    %r8,  %r10              /* &A[i][k]                        */

    cmpq    $2, %r13
    jb      .Lk1_check

/* ---- k unrolled by two ---- */
.Lk2_loop:
    vmulsd  (%r10), %xmm0, %xmm2    /* t0 = alpha*A[i][k]              */
    vbroadcastsd %xmm2, %ymm2
    vmulsd  8(%r10), %xmm0, %xmm3   /* t1 = alpha*A[i][k+1]            */
    vbroadcastsd %xmm3, %ymm3
    leaq    (%r11,%rbx), %r15       /* B row k+1                       */
    xorq    %rax, %rax

.Lk2_j8:
    cmpq    %r14, %rax
    jae     .Lk2_j4
    vmovupd (%r11,%rax,8),   %ymm8
    vmovupd 32(%r11,%rax,8), %ymm9
    vmulpd  %ymm2, %ymm8,  %ymm8
    vmulpd  %ymm2, %ymm9,  %ymm9
    vmovupd (%r15,%rax,8),   %ymm10
    vmovupd 32(%r15,%rax,8), %ymm11
    vmulpd  %ymm3, %ymm10, %ymm10
    vmulpd  %ymm3, %ymm11, %ymm11
    vaddpd  (%rcx,%rax,8),   %ymm8, %ymm8
    vaddpd  32(%rcx,%rax,8), %ymm9, %ymm9
    vaddpd  %ymm10, %ymm8, %ymm8
    vaddpd  %ymm11, %ymm9, %ymm9
    vmovupd %ymm8, (%rcx,%rax,8)
    vmovupd %ymm9, 32(%rcx,%rax,8)
    addq    $8, %rax
    jmp     .Lk2_j8

.Lk2_j4:                            /* executes at most once           */
    cmpq    %rdi, %rax
    jae     .Lk2_j1
    vmovupd (%r11,%rax,8), %ymm8
    vmulpd  %ymm2, %ymm8, %ymm8
    vmovupd (%r15,%rax,8), %ymm10
    vmulpd  %ymm3, %ymm10, %ymm10
    vaddpd  (%rcx,%rax,8), %ymm8, %ymm8
    vaddpd  %ymm10, %ymm8, %ymm8
    vmovupd %ymm8, (%rcx,%rax,8)
    addq    $4, %rax

.Lk2_j1:
    cmpq    %rsi, %rax
    jae     .Lk2_next
    vmulsd  (%r11,%rax,8), %xmm2, %xmm8
    vmulsd  (%r15,%rax,8), %xmm3, %xmm10
    vaddsd  (%rcx,%rax,8), %xmm8, %xmm8
    vaddsd  %xmm10, %xmm8, %xmm8
    vmovsd  %xmm8, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lk2_j1

.Lk2_next:
    addq    $16, %r10               /* advance A by 2 elements         */
    leaq    (%r11,%rbx,2), %r11     /* advance B by 2 rows             */
    subq    $2, %r13
    cmpq    $2, %r13
    jae     .Lk2_loop

/* ---- odd remaining k ---- */
.Lk1_check:
    testq   %r13, %r13
    jz      .Lk_done
    vmulsd  (%r10), %xmm0, %xmm2    /* t0 = alpha*A[i][k]              */
    vbroadcastsd %xmm2, %ymm2
    xorq    %rax, %rax
.Lk1_j8:
    cmpq    %r14, %rax
    jae     .Lk1_j4
    vmulpd  (%r11,%rax,8),   %ymm2, %ymm8
    vmulpd  32(%r11,%rax,8), %ymm2, %ymm9
    vaddpd  (%rcx,%rax,8),   %ymm8, %ymm8
    vaddpd  32(%rcx,%rax,8), %ymm9, %ymm9
    vmovupd %ymm8, (%rcx,%rax,8)
    vmovupd %ymm9, 32(%rcx,%rax,8)
    addq    $8, %rax
    jmp     .Lk1_j8
.Lk1_j4:                            /* executes at most once           */
    cmpq    %rdi, %rax
    jae     .Lk1_j1
    vmulpd  (%r11,%rax,8), %ymm2, %ymm8
    vaddpd  (%rcx,%rax,8), %ymm8, %ymm8
    vmovupd %ymm8, (%rcx,%rax,8)
    addq    $4, %rax
.Lk1_j1:
    cmpq    %rsi, %rax
    jae     .Lk_done
    vmulsd  (%r11,%rax,8), %xmm2, %xmm8
    vaddsd  (%rcx,%rax,8), %xmm8, %xmm8
    vmovsd  %xmm8, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lk1_j1

.Lk_done:
    addq    %rbx, %rcx              /* next C row                      */
    addq    %rbp, %r8               /* next A row                      */
    subq    $1, %r12
    jnz     .Li_loop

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
