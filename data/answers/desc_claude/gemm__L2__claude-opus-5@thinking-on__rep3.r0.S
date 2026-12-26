/* gemm: C = alpha*A*B + beta*C
 *   void gemm(long ni, long nj, long nk, double alpha, double beta,
 *             double *C, const double *A, const double *B)
 *
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 *
 * Strategy:
 *   Pass 1: scale C by beta (C is contiguous, ni*nj elements).
 *   Pass 2: blocked over columns of C/B (16 / 8 / 4 / 1 wide), for each
 *           column block loop over rows i and accumulate over k in
 *           vector registers, then C += alpha * acc.
 *           Loop order (jblock, i, k) keeps the current B column strip
 *           hot in cache across all rows i.
 *
 * Uses only SSE2/AVX/AVX2 (no FMA, no AVX-512).
 */

    .text
    .globl gemm
    .type   gemm, @function
gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Lret
    testq   %rsi, %rsi
    jle     .Lret

/* ---------------- pass 1: C *= beta ---------------- */
    movq    %rdi, %rax
    imulq   %rsi, %rax              /* n = ni*nj                     */
    vbroadcastsd %xmm1, %ymm1       /* beta in all lanes             */
    movq    %rcx, %r10              /* running pointer into C        */

.Lb4:
    cmpq    $4, %rax
    jl      .Lb1
    vmulpd  (%r10), %ymm1, %ymm2
    vmovupd %ymm2, (%r10)
    addq    $32, %r10
    subq    $4, %rax
    jmp     .Lb4
.Lb1:
    testq   %rax, %rax
    jle     .Lbdone
.Lb1l:
    vmulsd  (%r10), %xmm1, %xmm2
    vmovsd  %xmm2, (%r10)
    addq    $8, %r10
    decq    %rax
    jnz     .Lb1l
.Lbdone:

/* ---------------- pass 2: C += alpha*A*B ---------------- */
    testq   %rdx, %rdx
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm14      /* alpha in all lanes            */

    movq    %rsi, %rbx
    shlq    $3, %rbx                /* rbx = nj*8 (row stride B,C)   */
    movq    %rdx, %r12
    shlq    $3, %r12                /* r12 = nk*8 (row stride A)     */

    xorq    %r10, %r10              /* r10 = byte offset of col block */
    movq    %rsi, %r11              /* r11 = columns remaining       */

/* ======== 16 columns at a time ======== */
.Lj16:
    cmpq    $16, %r11
    jl      .Lj8

    movq    %rdi, %r13              /* row counter                   */
    movq    %r8,  %r14              /* A row pointer                 */
    leaq    (%rcx,%r10), %r15       /* C + colblock                  */
.Li16:
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    leaq    (%r9,%r10), %rbp        /* B + colblock, row k=0         */
    movq    %r14, %rax              /* &A[i][0]                      */
    leaq    (%r14,%r12), %rdx       /* &A[i][nk]                     */
.Lk16:
    vbroadcastsd (%rax), %ymm1
    vmulpd  (%rbp),   %ymm1, %ymm6
    vmulpd  32(%rbp), %ymm1, %ymm7
    vmulpd  64(%rbp), %ymm1, %ymm8
    vmulpd  96(%rbp), %ymm1, %ymm9
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm9, %ymm5, %ymm5
    addq    $8, %rax
    addq    %rbx, %rbp
    cmpq    %rdx, %rax
    jne     .Lk16

    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  (%r15), %ymm2, %ymm2
    vmovupd %ymm2, (%r15)
    vmulpd  %ymm14, %ymm3, %ymm3
    vaddpd  32(%r15), %ymm3, %ymm3
    vmovupd %ymm3, 32(%r15)
    vmulpd  %ymm14, %ymm4, %ymm4
    vaddpd  64(%r15), %ymm4, %ymm4
    vmovupd %ymm4, 64(%r15)
    vmulpd  %ymm14, %ymm5, %ymm5
    vaddpd  96(%r15), %ymm5, %ymm5
    vmovupd %ymm5, 96(%r15)

    addq    %rbx, %r15              /* next C row                    */
    addq    %r12, %r14              /* next A row                    */
    decq    %r13
    jnz     .Li16

    addq    $128, %r10
    subq    $16, %r11
    jmp     .Lj16

/* ======== 8 columns ======== */
.Lj8:
    cmpq    $8, %r11
    jl      .Lj4

    movq    %rdi, %r13
    movq    %r8,  %r14
    leaq    (%rcx,%r10), %r15
.Li8:
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    leaq    (%r9,%r10), %rbp
    movq    %r14, %rax
    leaq    (%r14,%r12), %rdx
.Lk8:
    vbroadcastsd (%rax), %ymm1
    vmulpd  (%rbp),   %ymm1, %ymm6
    vmulpd  32(%rbp), %ymm1, %ymm7
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $8, %rax
    addq    %rbx, %rbp
    cmpq    %rdx, %rax
    jne     .Lk8

    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  (%r15), %ymm2, %ymm2
    vmovupd %ymm2, (%r15)
    vmulpd  %ymm14, %ymm3, %ymm3
    vaddpd  32(%r15), %ymm3, %ymm3
    vmovupd %ymm3, 32(%r15)

    addq    %rbx, %r15
    addq    %r12, %r14
    decq    %r13
    jnz     .Li8

    addq    $64, %r10
    subq    $8, %r11

/* ======== 4 columns ======== */
.Lj4:
    cmpq    $4, %r11
    jl      .Lj1

    movq    %rdi, %r13
    movq    %r8,  %r14
    leaq    (%rcx,%r10), %r15
.Li4:
    vxorpd  %ymm2, %ymm2, %ymm2
    leaq    (%r9,%r10), %rbp
    movq    %r14, %rax
    leaq    (%r14,%r12), %rdx
.Lk4:
    vbroadcastsd (%rax), %ymm1
    vmulpd  (%rbp), %ymm1, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    addq    $8, %rax
    addq    %rbx, %rbp
    cmpq    %rdx, %rax
    jne     .Lk4

    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  (%r15), %ymm2, %ymm2
    vmovupd %ymm2, (%r15)

    addq    %rbx, %r15
    addq    %r12, %r14
    decq    %r13
    jnz     .Li4

    addq    $32, %r10
    subq    $4, %r11

/* ======== remaining single columns ======== */
.Lj1:
    testq   %r11, %r11
    jle     .Ldone
.Lj1o:
    movq    %rdi, %r13
    movq    %r8,  %r14
    leaq    (%rcx,%r10), %r15
.Li1:
    vxorpd  %xmm2, %xmm2, %xmm2
    leaq    (%r9,%r10), %rbp
    movq    %r14, %rax
    leaq    (%r14,%r12), %rdx
.Lk1:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rbp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    addq    $8, %rax
    addq    %rbx, %rbp
    cmpq    %rdx, %rax
    jne     .Lk1

    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r15), %xmm2, %xmm2
    vmovsd  %xmm2, (%r15)

    addq    %rbx, %r15
    addq    %r12, %r14
    decq    %r13
    jnz     .Li1

    addq    $8, %r10
    decq    %r11
    jnz     .Lj1o

.Ldone:
.Lret:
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
