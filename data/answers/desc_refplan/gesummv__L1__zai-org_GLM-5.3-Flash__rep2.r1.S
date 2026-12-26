# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64: rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A,
# rdx = B, rcx = tmp, r8 = x, r9 = y.
#
# For each row i:
#   tmp[i] = sum_j A[i][j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*sum_j B[i][j]*x[j]

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    movq    %rdi, %rax              # rax = n & -4 : vectorized column limit
    andq    $-4, %rax
    xorl    %r10d, %r10d            # r10 = row index i

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator for the A row
    vxorpd  %ymm3, %ymm3, %ymm3     # accumulator for the B row
    xorl    %r11d, %r11d            # r11 = column index j
    testq   %rax, %rax
    jz      .Lreduce

.Lvec_loop:
    vmovupd (%r8,%r11,8), %ymm4             # x[j..j+3]
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5     # A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm5     # B[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lvec_loop

.Lreduce:
    # reduce the A-row accumulator to a scalar in xmm2
    vextractf128    $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd       %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    # reduce the B-row accumulator to a scalar in xmm3
    vextractf128    $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd       %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    movq    %rax, %r11              # tail columns if n is not a multiple of 4
.Lscalar_loop:
    cmpq    %rdi, %r11
    jae     .Lstore
    vmovsd  (%r8,%r11,8), %xmm4             # x[j]
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5     # A[i][j] * x[j]
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm5     # B[i][j] * x[j]
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %r11
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = A sum
    vmulsd  %xmm2, %xmm0, %xmm4     # alpha * tmp[i]
    vmulsd  %xmm3, %xmm1, %xmm5     # beta  * B sum
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)     # y[i]

    leaq    (%rsi,%rdi,8), %rsi     # advance A row pointer by 8*n bytes
    leaq    (%rdx,%rdi,8), %rdx     # advance B row pointer by 8*n bytes
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret
.size   gesummv, .-gesummv
