/* mm2: tmp = alpha*A*B ; D = beta*D + tmp*C
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 *   ni rdi, nj rsi, nk rdx, nl rcx, tmp r8, A r9,
 *   B 16(%rbp), C 24(%rbp), D 32(%rbp)
 *   alpha xmm0, beta xmm1
 *
 * Both GEMM phases use the "scale-and-axpy" ordering
 *   for i: for k: row_out[*] += scalar * row_in[*]
 * so every vector access is unit stride.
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
    subq    $120, %rsp

    movq    16(%rbp), %rax          /* B */
    movq    24(%rbp), %r10          /* C */
    movq    32(%rbp), %r11          /* D */

    movq    %rdi, -64(%rbp)         /* ni    */
    movq    %rsi, -72(%rbp)         /* nj    */
    movq    %rdx, -80(%rbp)         /* nk    */
    movq    %rcx, -88(%rbp)         /* nl    */
    movq    %r8,  -96(%rbp)         /* tmp   */
    movq    %r9,  -104(%rbp)        /* A     */
    movq    %rax, -112(%rbp)        /* B     */
    movq    %r10, -120(%rbp)        /* C     */
    movq    %r11, -128(%rbp)        /* D     */
    vmovsd  %xmm0, -136(%rbp)       /* alpha */
    vmovsd  %xmm1, -144(%rbp)       /* beta  */

/* ============================================================
 * PHASE 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
 * ============================================================*/
    movq    -64(%rbp), %r12         /* i loop trip count */
    testq   %r12, %r12
    jle     .Lphase2
    movq    -72(%rbp), %r13         /* nj */
    testq   %r13, %r13
    jle     .Lphase2

    movq    -96(%rbp), %r14         /* tmpRow */
    movq    -104(%rbp), %r15        /* Arow   */

.Lp1_i:
    /* ---- tmp row <- 0 ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rbx, %rbx
    movq    %r13, %rax
    andq    $-16, %rax
    jz      .Lp1z8
.Lp1z16:
    vmovupd %ymm0, (%r14,%rbx,8)
    vmovupd %ymm0, 32(%r14,%rbx,8)
    vmovupd %ymm0, 64(%r14,%rbx,8)
    vmovupd %ymm0, 96(%r14,%rbx,8)
    addq    $16, %rbx
    cmpq    %rax, %rbx
    jb      .Lp1z16
.Lp1z8:
    movq    %r13, %rax
    subq    %rbx, %rax
    cmpq    $8, %rax
    jb      .Lp1z4
    vmovupd %ymm0, (%r14,%rbx,8)
    vmovupd %ymm0, 32(%r14,%rbx,8)
    addq    $8, %rbx
.Lp1z4:
    movq    %r13, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jb      .Lp1z1c
    vmovupd %ymm0, (%r14,%rbx,8)
    addq    $4, %rbx
.Lp1z1c:
    cmpq    %r13, %rbx
    jae     .Lp1_zeroed
.Lp1z1:
    vmovsd  %xmm0, (%r14,%rbx,8)
    addq    $1, %rbx
    cmpq    %r13, %rbx
    jb      .Lp1z1
.Lp1_zeroed:

    /* ---- for k: tmpRow += (alpha*A[i][k]) * B[k][*] ---- */
    movq    -80(%rbp), %rcx         /* nk */
    testq   %rcx, %rcx
    jle     .Lp1_inext
    movq    -112(%rbp), %rdx        /* Bk */
    xorq    %r8, %r8                /* k  */

.Lp1_k:
    vmovsd  (%r15,%r8,8), %xmm1
    vmulsd  -136(%rbp), %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorq    %rbx, %rbx
    movq    %r13, %rax
    andq    $-8, %rax
    jz      .Lp1k4
.Lp1k8:
    vmovupd (%rdx,%rbx,8), %ymm2
    vmovupd 32(%rdx,%rbx,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r14,%rbx,8), %ymm2, %ymm2
    vaddpd  32(%r14,%rbx,8), %ymm3, %ymm3
    vmovupd %ymm2, (%r14,%rbx,8)
    vmovupd %ymm3, 32(%r14,%rbx,8)
    addq    $8, %rbx
    cmpq    %rax, %rbx
    jb      .Lp1k8
.Lp1k4:
    movq    %r13, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jb      .Lp1k1c
    vmovupd (%rdx,%rbx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r14,%rbx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rbx,8)
    addq    $4, %rbx
.Lp1k1c:
    cmpq    %r13, %rbx
    jae     .Lp1_kdone
.Lp1k1:
    vmovsd  (%rdx,%rbx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r14,%rbx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rbx,8)
    addq    $1, %rbx
    cmpq    %r13, %rbx
    jb      .Lp1k1
.Lp1_kdone:
    leaq    (%rdx,%r13,8), %rdx     /* Bk += nj */
    addq    $1, %r8
    cmpq    %rcx, %r8
    jb      .Lp1_k

.Lp1_inext:
    leaq    (%r14,%r13,8), %r14     /* tmpRow += nj */
    movq    -80(%rbp), %rax
    leaq    (%r15,%rax,8), %r15     /* Arow += nk */
    subq    $1, %r12
    jnz     .Lp1_i

/* ============================================================
 * PHASE 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
 * ============================================================*/
.Lphase2:
    movq    -64(%rbp), %r12         /* ni */
    testq   %r12, %r12
    jle     .Ldone
    movq    -88(%rbp), %r13         /* nl */
    testq   %r13, %r13
    jle     .Ldone

    movq    -128(%rbp), %r14        /* Drow   */
    movq    -96(%rbp), %r15         /* tmpRow */

.Lp2_i:
    /* ---- D row *= beta ---- */
    vbroadcastsd -144(%rbp), %ymm0
    xorq    %rbx, %rbx
    movq    %r13, %rax
    andq    $-8, %rax
    jz      .Lp2s4
.Lp2s8:
    vmovupd (%r14,%rbx,8), %ymm2
    vmovupd 32(%r14,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm2, (%r14,%rbx,8)
    vmovupd %ymm3, 32(%r14,%rbx,8)
    addq    $8, %rbx
    cmpq    %rax, %rbx
    jb      .Lp2s8
.Lp2s4:
    movq    %r13, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jb      .Lp2s1c
    vmovupd (%r14,%rbx,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rbx,8)
    addq    $4, %rbx
.Lp2s1c:
    cmpq    %r13, %rbx
    jae     .Lp2_scaled
.Lp2s1:
    vmovsd  (%r14,%rbx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rbx,8)
    addq    $1, %rbx
    cmpq    %r13, %rbx
    jb      .Lp2s1
.Lp2_scaled:

    /* ---- for k in 0..nj-1: Drow += tmp[i][k] * C[k][*] ---- */
    movq    -72(%rbp), %rcx         /* nj */
    testq   %rcx, %rcx
    jle     .Lp2_inext
    movq    -120(%rbp), %rdx        /* Ck */
    xorq    %r8, %r8

.Lp2_k:
    vbroadcastsd (%r15,%r8,8), %ymm1

    xorq    %rbx, %rbx
    movq    %r13, %rax
    andq    $-8, %rax
    jz      .Lp2k4
.Lp2k8:
    vmovupd (%rdx,%rbx,8), %ymm2
    vmovupd 32(%rdx,%rbx,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r14,%rbx,8), %ymm2, %ymm2
    vaddpd  32(%r14,%rbx,8), %ymm3, %ymm3
    vmovupd %ymm2, (%r14,%rbx,8)
    vmovupd %ymm3, 32(%r14,%rbx,8)
    addq    $8, %rbx
    cmpq    %rax, %rbx
    jb      .Lp2k8
.Lp2k4:
    movq    %r13, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jb      .Lp2k1c
    vmovupd (%rdx,%rbx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r14,%rbx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rbx,8)
    addq    $4, %rbx
.Lp2k1c:
    cmpq    %r13, %rbx
    jae     .Lp2_kdone
.Lp2k1:
    vmovsd  (%rdx,%rbx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r14,%rbx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rbx,8)
    addq    $1, %rbx
    cmpq    %r13, %rbx
    jb      .Lp2k1
.Lp2_kdone:
    leaq    (%rdx,%r13,8), %rdx     /* Ck += nl */
    addq    $1, %r8
    cmpq    %rcx, %r8
    jb      .Lp2_k

.Lp2_inext:
    leaq    (%r14,%r13,8), %r14     /* Drow += nl */
    movq    -72(%rbp), %rax
    leaq    (%r15,%rax,8), %r15     /* tmpRow += nj */
    subq    $1, %r12
    jnz     .Lp2_i

.Ldone:
    vzeroupper
    addq    $120, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
