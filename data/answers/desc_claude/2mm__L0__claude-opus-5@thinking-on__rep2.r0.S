/* mm2: tmp = alpha*A*B ; D = beta*D + tmp*C
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * rdi = ni, rsi = nj, rdx = nk, rcx = nl
 * xmm0 = alpha, xmm1 = beta
 * r8 = tmp, r9 = A
 * 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
 *
 * Loop order is i-k-j, which accumulates each output element over k in
 * increasing order exactly like the reference scalar code (no FMA is used),
 * so results are bit-identical to the reference.
 */

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    movq    %r8, -48(%rbp)              /* save tmp base for phase 2 */
    movq    16(%rbp), %r10              /* B */

    vbroadcastsd %xmm0, %ymm14          /* alpha */
    vbroadcastsd %xmm1, %ymm13          /* beta  */

    testq   %rdi, %rdi
    jle     .Ldone

/* ======================================================================
 * Phase 1:  tmp[i][j] = sum_k alpha*A[i][k]*B[k][j]
 * ====================================================================== */
    movq    %rdi, %r12                  /* i counter */
    movq    %r8,  %r13                  /* tmp row pointer */
    movq    %r9,  %r14                  /* A row pointer   */

.L1i:
    /* ---- zero tmp row (nj doubles at %r13) ---- */
    xorq    %rax, %rax
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rsi, %r15
    subq    $4, %r15
.L1z4:
    cmpq    %r15, %rax
    jg      .L1z1
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1z4
.L1z1:
    cmpq    %rsi, %rax
    jge     .L1zd
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .L1z1
.L1zd:

    testq   %rdx, %rdx
    jle     .L1kend
    movq    %rdx, %r11                  /* k counter   */
    movq    %r10, %rbx                  /* B row ptr   */
    movq    %r14, %r8                   /* &A[i][k]    */

.L1k:
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1        /* alpha * A[i][k] */
    vbroadcastsd %xmm1, %ymm1

    xorq    %rax, %rax
    movq    %rsi, %r15
    subq    $16, %r15
.L1j16:
    cmpq    %r15, %rax
    jg      .L1j4pre
    vmovupd   (%rbx,%rax,8), %ymm2
    vmovupd 32(%rbx,%rax,8), %ymm3
    vmovupd 64(%rbx,%rax,8), %ymm4
    vmovupd 96(%rbx,%rax,8), %ymm5
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd    (%r13,%rax,8), %ymm2, %ymm2
    vaddpd  32(%r13,%rax,8), %ymm3, %ymm3
    vaddpd  64(%r13,%rax,8), %ymm4, %ymm4
    vaddpd  96(%r13,%rax,8), %ymm5, %ymm5
    vmovupd %ymm2,   (%r13,%rax,8)
    vmovupd %ymm3, 32(%r13,%rax,8)
    vmovupd %ymm4, 64(%r13,%rax,8)
    vmovupd %ymm5, 96(%r13,%rax,8)
    addq    $16, %rax
    jmp     .L1j16
.L1j4pre:
    addq    $12, %r15                   /* r15 = nj - 4 */
.L1j4:
    cmpq    %r15, %rax
    jg      .L1j1
    vmovupd (%rbx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1j4
.L1j1:
    cmpq    %rsi, %rax
    jge     .L1jd
    vmovsd  (%rbx,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .L1j1
.L1jd:
    addq    $8, %r8
    leaq    (%rbx,%rsi,8), %rbx
    decq    %r11
    jne     .L1k

.L1kend:
    leaq    (%r13,%rsi,8), %r13
    leaq    (%r14,%rdx,8), %r14
    decq    %r12
    jne     .L1i

/* ======================================================================
 * Phase 2:  D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
 * ====================================================================== */
    movq    -48(%rbp), %r13             /* tmp row pointer */
    movq    24(%rbp), %r9               /* C base          */
    movq    32(%rbp), %rbx              /* D row pointer   */
    movq    %rdi, %r12                  /* i counter       */

.L2i:
    /* ---- D row *= beta (nl doubles at %rbx) ---- */
    xorq    %rax, %rax
    movq    %rcx, %r15
    subq    $4, %r15
.L2s4:
    cmpq    %r15, %rax
    jg      .L2s1
    vmovupd (%rbx,%rax,8), %ymm2
    vmulpd  %ymm13, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rax,8)
    addq    $4, %rax
    jmp     .L2s4
.L2s1:
    cmpq    %rcx, %rax
    jge     .L2sd
    vmovsd  (%rbx,%rax,8), %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%rax,8)
    incq    %rax
    jmp     .L2s1
.L2sd:

    testq   %rsi, %rsi
    jle     .L2kend
    movq    %rsi, %r11                  /* k counter (over nj) */
    movq    %r9,  %r14                  /* C row pointer       */
    movq    %r13, %r8                   /* &tmp[i][k]          */

.L2k:
    vbroadcastsd (%r8), %ymm1           /* tmp[i][k] */

    xorq    %rax, %rax
    movq    %rcx, %r15
    subq    $16, %r15
.L2j16:
    cmpq    %r15, %rax
    jg      .L2j4pre
    vmovupd   (%r14,%rax,8), %ymm2
    vmovupd 32(%r14,%rax,8), %ymm3
    vmovupd 64(%r14,%rax,8), %ymm4
    vmovupd 96(%r14,%rax,8), %ymm5
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd    (%rbx,%rax,8), %ymm2, %ymm2
    vaddpd  32(%rbx,%rax,8), %ymm3, %ymm3
    vaddpd  64(%rbx,%rax,8), %ymm4, %ymm4
    vaddpd  96(%rbx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm2,   (%rbx,%rax,8)
    vmovupd %ymm3, 32(%rbx,%rax,8)
    vmovupd %ymm4, 64(%rbx,%rax,8)
    vmovupd %ymm5, 96(%rbx,%rax,8)
    addq    $16, %rax
    jmp     .L2j16
.L2j4pre:
    addq    $12, %r15                   /* r15 = nl - 4 */
.L2j4:
    cmpq    %r15, %rax
    jg      .L2j1
    vmovupd (%r14,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rax,8)
    addq    $4, %rax
    jmp     .L2j4
.L2j1:
    cmpq    %rcx, %rax
    jge     .L2jd
    vmovsd  (%r14,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%rax,8)
    incq    %rax
    jmp     .L2j1
.L2jd:
    addq    $8, %r8
    leaq    (%r14,%rcx,8), %r14
    decq    %r11
    jne     .L2k

.L2kend:
    leaq    (%rbx,%rcx,8), %rbx
    leaq    (%r13,%rsi,8), %r13
    decq    %r12
    jne     .L2i

.Ldone:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
