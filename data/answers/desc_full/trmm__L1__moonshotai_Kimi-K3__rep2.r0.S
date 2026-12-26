/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * For each row i (increasing):
 *   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Strategy: for row i, accumulate contributions of rows k>i into row i
 * (B[i][:] += A[k][i] * B[k][:]) using AVX, then scale row i by alpha.
 * Rows k>i have not been updated yet, so in-place accumulation is valid.
 * Only the strictly-lower-triangular entries A[k][i] (k > i) are read.
 */
    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm7       /* ymm7 = {alpha, alpha, alpha, alpha} */

    movq    %rdi, %r12
    shlq    $3, %r12                /* r12 = 8*m = A row stride (bytes) */
    movq    %rsi, %r13
    shlq    $3, %r13                /* r13 = 8*n = B row stride (bytes) */

    movq    %rcx, %r9               /* r9  = &B[i][0]                 */
    leaq    (%rdx,%r12), %r14       /* r14 = &A[i+1][i]  (for i = 0)  */
    movq    %rdi, %r15
    decq    %r15                    /* r15 = k-terms for row i = m-1-i */

.row_loop:
    testq   %rdi, %rdi
    jle     .done                   /* rdi counts rows remaining       */

    movq    %r14, %r11              /* r11 = &A[k][i], k = i+1         */
    leaq    (%r9,%r13), %rbx        /* rbx = &B[k][0], k = i+1         */
    movq    %r15, %rcx              /* rcx = remaining k iterations    */

.k_loop:
    testq   %rcx, %rcx
    jle     .scale_row

    vbroadcastsd (%r11), %ymm5      /* ymm5 = {a,a,a,a}, a = A[k][i]   */
    addq    %r12, %r11              /* advance to &A[k+1][i]           */

    xorq    %r10, %r10              /* j = 0                           */
.k_j16:
    movq    %rsi, %rax
    subq    %r10, %rax
    cmpq    $16, %rax
    jl      .k_j8
    vmovupd   (%rbx,%r10,8), %ymm0
    vmovupd 32(%rbx,%r10,8), %ymm1
    vmovupd 64(%rbx,%r10,8), %ymm2
    vmovupd 96(%rbx,%r10,8), %ymm3
    vmulpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd    (%r9,%r10,8), %ymm0, %ymm0
    vaddpd  32(%r9,%r10,8), %ymm1, %ymm1
    vaddpd  64(%r9,%r10,8), %ymm2, %ymm2
    vaddpd  96(%r9,%r10,8), %ymm3, %ymm3
    vmovupd %ymm0,   (%r9,%r10,8)
    vmovupd %ymm1, 32(%r9,%r10,8)
    vmovupd %ymm2, 64(%r9,%r10,8)
    vmovupd %ymm3, 96(%r9,%r10,8)
    addq    $16, %r10
    jmp     .k_j16
.k_j8:
    cmpq    $8, %rax
    jl      .k_j4
    vmovupd   (%rbx,%r10,8), %ymm0
    vmovupd 32(%rbx,%r10,8), %ymm1
    vmulpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm1, %ymm1
    vaddpd    (%r9,%r10,8), %ymm0, %ymm0
    vaddpd  32(%r9,%r10,8), %ymm1, %ymm1
    vmovupd %ymm0,   (%r9,%r10,8)
    vmovupd %ymm1, 32(%r9,%r10,8)
    addq    $8, %r10
    subq    $8, %rax
.k_j4:
    cmpq    $4, %rax
    jl      .k_j2
    vmovupd (%rbx,%r10,8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  (%r9,%r10,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%r10,8)
    addq    $4, %r10
    subq    $4, %rax
.k_j2:
    cmpq    $2, %rax
    jl      .k_j1
    vmovupd (%rbx,%r10,8), %xmm0
    vmulpd  %xmm5, %xmm0, %xmm0
    vaddpd  (%r9,%r10,8), %xmm0, %xmm0
    vmovupd %xmm0, (%r9,%r10,8)
    addq    $2, %r10
    subq    $2, %rax
.k_j1:
    testq   %rax, %rax
    jle     .k_next
    vmovsd  (%rbx,%r10,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  (%r9,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r10,8)
.k_next:
    addq    %r13, %rbx              /* advance to &B[k+1][0]           */
    decq    %rcx
    jmp     .k_loop

.scale_row:                         /* B[i][:] *= alpha                */
    xorq    %r10, %r10
.s_j8:
    movq    %rsi, %rax
    subq    %r10, %rax
    cmpq    $8, %rax
    jl      .s_j4
    vmovupd   (%r9,%r10,8), %ymm0
    vmovupd 32(%r9,%r10,8), %ymm1
    vmulpd  %ymm7, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm1, %ymm1
    vmovupd %ymm0,   (%r9,%r10,8)
    vmovupd %ymm1, 32(%r9,%r10,8)
    addq    $8, %r10
    jmp     .s_j8
.s_j4:
    cmpq    $4, %rax
    jl      .s_j2
    vmovupd (%r9,%r10,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%r10,8)
    addq    $4, %r10
    subq    $4, %rax
.s_j2:
    cmpq    $2, %rax
    jl      .s_j1
    vmovupd (%r9,%r10,8), %xmm0
    vmulpd  %xmm7, %xmm0, %xmm0
    vmovupd %xmm0, (%r9,%r10,8)
    addq    $2, %r10
    subq    $2, %rax
.s_j1:
    testq   %rax, %rax
    jle     .row_next
    vmovsd  (%r9,%r10,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r10,8)

.row_next:
    addq    %r13, %r9               /* &B[i+1][0]                      */
    addq    %r12, %r14
    addq    $8, %r14                /* &A[(i+1)+1][i+1] = old + (m+1)*8 */
    decq    %r15                    /* one fewer k term for next row   */
    decq    %rdi
    jmp     .row_loop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
