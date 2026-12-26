    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * Only interior elements 1 .. n-2 are written; 0 and n-1 are fixed.
 * Each pass is vectorized 4-wide with AVX (unaligned overlapping loads):
 *   X[i] = (Y[i-1] + Y[i] + Y[i+1]) / 3.0
 * The vector body is safe because i <= n-5 implies the highest index
 * touched is i+4 <= n-1, which is a valid (boundary) array element.
 */
jacobi1d:
    vbroadcastsd .LCthree(%rip), %ymm4   /* ymm4 = {3.0, 3.0, 3.0, 3.0} */
    leaq    -2(%rsi), %r9                /* r9  = n-2 (last interior index) */
    leaq    -5(%rsi), %r10               /* r10 = n-5 (max i for 4-wide step) */

    testq   %rdi, %rdi
    jle     .Lret

.Ltloop:
    /* ---- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---- */
    movl    $1, %eax                     /* i = 1 */
    cmpq    %r10, %rax
    jg      .Lp1_scalar                  /* n < 6: no full vector step */
    .p2align 4
.Lp1_vloop:
    vmovupd -8(%rdx,%rax,8), %ymm0       /* A[i-1 .. i+2] */
    vmovupd  0(%rdx,%rax,8), %ymm1       /* A[i   .. i+3] */
    vmovupd  8(%rdx,%rax,8), %ymm2       /* A[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rcx,%rax,8)        /* B[i .. i+3] */
    addq    $4, %rax
    cmpq    %r10, %rax
    jle     .Lp1_vloop
.Lp1_scalar:
    cmpq    %r9, %rax
    jg      .Lp1_done                    /* up to 3 leftover elements */
    .p2align 4
.Lp1_sloop:
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd   0(%rdx,%rax,8), %xmm0, %xmm0
    vaddsd   8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rcx,%rax,8)
    addq    $1, %rax
    cmpq    %r9, %rax
    jle     .Lp1_sloop
.Lp1_done:

    /* ---- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---- */
    movl    $1, %eax                     /* i = 1 */
    cmpq    %r10, %rax
    jg      .Lp2_scalar
    .p2align 4
.Lp2_vloop:
    vmovupd -8(%rcx,%rax,8), %ymm0       /* B[i-1 .. i+2] */
    vmovupd  0(%rcx,%rax,8), %ymm1       /* B[i   .. i+3] */
    vmovupd  8(%rcx,%rax,8), %ymm2       /* B[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rdx,%rax,8)        /* A[i .. i+3] */
    addq    $4, %rax
    cmpq    %r10, %rax
    jle     .Lp2_vloop
.Lp2_scalar:
    cmpq    %r9, %rax
    jg      .Lp2_done
    .p2align 4
.Lp2_sloop:
    vmovsd  -8(%rcx,%rax,8), %xmm0
    vaddsd   0(%rcx,%rax,8), %xmm0, %xmm0
    vaddsd   8(%rcx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %r9, %rax
    jle     .Lp2_sloop
.Lp2_done:

    subq    $1, %rdi
    jne     .Ltloop

.Lret:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LCthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
