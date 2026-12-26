    .text
    .globl  gesummv
    .type   gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta
# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
# rsi/rdx advance row by row (8*n bytes per row)
# r10 = i, r11 = j, rax = n & -4
# ymm2 = A-row accumulator, ymm3 = B-row accumulator
gesummv:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & -4 (vector loop bound)
    xorq    %r10, %r10              # i = 0
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # sumA = 0
    vxorpd  %ymm3, %ymm3, %ymm3     # sumB = 0
    xorq    %r11, %r11              # j = 0
    testq   %rax, %rax
    jz      .Ltail                  # fewer than 4 columns: skip vector part
.Lvec:
    vmovupd (%rsi,%r11,8), %ymm4    # A[i][j..j+3]
    vmovupd (%r8,%r11,8), %ymm5     # x[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2     # sumA += A[i][j..j+3] * x[j..j+3]
    vmovupd (%rdx,%r11,8), %ymm4    # B[i][j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3     # sumB += B[i][j..j+3] * x[j..j+3]
    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvec
    # reduce ymm2 (A) to a scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    # reduce ymm3 (B) to a scalar in xmm3
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
.Ltail:
    cmpq    %rdi, %r11
    jge     .Lstore                 # no remaining columns
.Lscalar:
    vmovsd  (%rsi,%r11,8), %xmm4    # A[i][j]
    vmulsd  (%r8,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # sumA += A[i][j] * x[j]
    vmovsd  (%rdx,%r11,8), %xmm5    # B[i][j]
    vmulsd  (%r8,%r11,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3     # sumB += B[i][j] * x[j]
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lscalar
.Lstore:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = sumA
    vmulsd  %xmm0, %xmm2, %xmm4     # alpha * sumA
    vmulsd  %xmm1, %xmm3, %xmm5     # beta * sumB
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)     # y[i] = alpha*sumA + beta*sumB
    leaq    (%rsi,%rdi,8), %rsi     # next row of A
    leaq    (%rdx,%rdi,8), %rdx     # next row of B
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow
    vzeroupper
    ret
    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
