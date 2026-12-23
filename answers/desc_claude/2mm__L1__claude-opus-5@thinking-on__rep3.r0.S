/* 2mm kernel: tmp = alpha*A*B ; D = beta*D + tmp*C
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Register/stack arguments (System V AMD64):
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8  = tmp, r9 = A
 *   16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D   (after push %rbp/mov %rsp,%rbp)
 */

    .text
    .globl  mm2
    .type   mm2,@function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp                 /* locals live below the saved regs */

    /* locals:
     *  -48(%rbp) = nk*8
     *  -56(%rbp) = nj*8
     *  -64(%rbp) = nl*8
     *  -72(%rbp) = ni
     */
    movq    %rdx, %rax
    shlq    $3, %rax
    movq    %rax, -48(%rbp)           /* nk8 */
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, -56(%rbp)           /* nj8 */
    movq    %rcx, %rax
    shlq    $3, %rax
    movq    %rax, -64(%rbp)           /* nl8 */
    movq    %rdi, -72(%rbp)           /* ni  */

    movq    16(%rbp), %r10            /* B */
    movq    24(%rbp), %r11            /* C */

    vbroadcastsd %xmm0, %ymm15        /* alpha */
    vbroadcastsd %xmm1, %ymm14        /* beta  */

    testq   %rdi, %rdi
    jle     .Lepilogue

/* ===================================================================
 *  Phase 1 :  tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
 *  r9  = A row pointer        r12 = tmp row pointer
 *  r14 = remaining j          rbx = byte offset in j
 *  r13 = B pointer            rax = byte offset in k
 *  rdi = i counter
 * =================================================================== */
    movq    %r8, %r12                 /* tmprow = tmp */

.LP1_I:
    movq    %rsi, %r14                /* jrem = nj */
    xorq    %rbx, %rbx                /* jofs = 0  */

/* ---- 16 columns at a time ---- */
.LP1_J16:
    cmpq    $16, %r14
    jb      .LP1_J4
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    leaq    (%r10,%rbx), %r13         /* Bp = B + jofs */
    xorq    %rax, %rax
.LP1_K16:
    vbroadcastsd (%r9,%rax), %ymm0
    vmulpd  (%r13), %ymm0, %ymm5
    vmulpd  32(%r13), %ymm0, %ymm6
    vmulpd  64(%r13), %ymm0, %ymm7
    vmulpd  96(%r13), %ymm0, %ymm8
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    addq    -56(%rbp), %r13           /* Bp += nj8 */
    addq    $8, %rax
    cmpq    -48(%rbp), %rax           /* k < nk ? */
    jb      .LP1_K16
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4
    vmovupd %ymm1, (%r12,%rbx)
    vmovupd %ymm2, 32(%r12,%rbx)
    vmovupd %ymm3, 64(%r12,%rbx)
    vmovupd %ymm4, 96(%r12,%rbx)
    addq    $128, %rbx
    subq    $16, %r14
    jmp     .LP1_J16

/* ---- 4 columns at a time ---- */
.LP1_J4:
    cmpq    $4, %r14
    jb      .LP1_J1
    vxorpd  %ymm1, %ymm1, %ymm1
    leaq    (%r10,%rbx), %r13
    xorq    %rax, %rax
.LP1_K4:
    vbroadcastsd (%r9,%rax), %ymm0
    vmulpd  (%r13), %ymm0, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    -56(%rbp), %r13
    addq    $8, %rax
    cmpq    -48(%rbp), %rax
    jb      .LP1_K4
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%r12,%rbx)
    addq    $32, %rbx
    subq    $4, %r14
    jmp     .LP1_J4

/* ---- single columns ---- */
.LP1_J1:
    testq   %r14, %r14
    jz      .LP1_ID
.LP1_J1L:
    vxorpd  %xmm1, %xmm1, %xmm1
    leaq    (%r10,%rbx), %r13
    xorq    %rax, %rax
.LP1_K1:
    vmovsd  (%r9,%rax), %xmm0
    vmulsd  (%r13), %xmm0, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    addq    -56(%rbp), %r13
    addq    $8, %rax
    cmpq    -48(%rbp), %rax
    jb      .LP1_K1
    vmulsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rbx)
    addq    $8, %rbx
    decq    %r14
    jnz     .LP1_J1L

.LP1_ID:
    addq    -48(%rbp), %r9            /* A   += nk8 */
    addq    -56(%rbp), %r12           /* tmp += nj8 */
    decq    %rdi
    jnz     .LP1_I

/* ===================================================================
 *  Phase 2 :  D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
 *  r9  = tmp row pointer      rbx = D row pointer
 *  r14 = remaining j          r12 = byte offset in j
 *  r13 = C pointer            rax = byte offset in k (over nj)
 *  rdi = i counter
 * =================================================================== */
    movq    -72(%rbp), %rdi           /* ni */
    movq    32(%rbp), %rbx            /* D  */
    movq    %r8, %r9                  /* tmprow = tmp */

.LP2_I:
    movq    %rcx, %r14                /* jrem = nl */
    xorq    %r12, %r12                /* jofs = 0  */

/* ---- 16 columns at a time ---- */
.LP2_J16:
    cmpq    $16, %r14
    jb      .LP2_J4
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    leaq    (%r11,%r12), %r13         /* Cp = C + jofs */
    xorq    %rax, %rax
.LP2_K16:
    vbroadcastsd (%r9,%rax), %ymm0
    vmulpd  (%r13), %ymm0, %ymm5
    vmulpd  32(%r13), %ymm0, %ymm6
    vmulpd  64(%r13), %ymm0, %ymm7
    vmulpd  96(%r13), %ymm0, %ymm8
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    addq    -64(%rbp), %r13           /* Cp += nl8 */
    addq    $8, %rax
    cmpq    -56(%rbp), %rax           /* k < nj ? */
    jb      .LP2_K16
    vmulpd  (%rbx,%r12), %ymm14, %ymm5
    vmulpd  32(%rbx,%r12), %ymm14, %ymm6
    vmulpd  64(%rbx,%r12), %ymm14, %ymm7
    vmulpd  96(%rbx,%r12), %ymm14, %ymm8
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    vmovupd %ymm1, (%rbx,%r12)
    vmovupd %ymm2, 32(%rbx,%r12)
    vmovupd %ymm3, 64(%rbx,%r12)
    vmovupd %ymm4, 96(%rbx,%r12)
    addq    $128, %r12
    subq    $16, %r14
    jmp     .LP2_J16

/* ---- 4 columns at a time ---- */
.LP2_J4:
    cmpq    $4, %r14
    jb      .LP2_J1
    vxorpd  %ymm1, %ymm1, %ymm1
    leaq    (%r11,%r12), %r13
    xorq    %rax, %rax
.LP2_K4:
    vbroadcastsd (%r9,%rax), %ymm0
    vmulpd  (%r13), %ymm0, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    -64(%rbp), %r13
    addq    $8, %rax
    cmpq    -56(%rbp), %rax
    jb      .LP2_K4
    vmulpd  (%rbx,%r12), %ymm14, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%r12)
    addq    $32, %r12
    subq    $4, %r14
    jmp     .LP2_J4

/* ---- single columns ---- */
.LP2_J1:
    testq   %r14, %r14
    jz      .LP2_ID
.LP2_J1L:
    vxorpd  %xmm1, %xmm1, %xmm1
    leaq    (%r11,%r12), %r13
    xorq    %rax, %rax
.LP2_K1:
    vmovsd  (%r9,%rax), %xmm0
    vmulsd  (%r13), %xmm0, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    addq    -64(%rbp), %r13
    addq    $8, %rax
    cmpq    -56(%rbp), %rax
    jb      .LP2_K1
    vmulsd  (%rbx,%r12), %xmm14, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%r12)
    addq    $8, %r12
    decq    %r14
    jnz     .LP2_J1L

.LP2_ID:
    addq    -56(%rbp), %r9            /* tmp += nj8 */
    addq    -64(%rbp), %rbx           /* D   += nl8 */
    decq    %rdi
    jnz     .LP2_I

.Lepilogue:
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
