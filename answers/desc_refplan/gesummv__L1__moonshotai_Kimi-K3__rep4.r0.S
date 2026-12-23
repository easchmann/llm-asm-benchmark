    .text
    .globl  gesummv
    .type   gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta,
# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
gesummv:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to a multiple of 4
    xorl    %r10d, %r10d            # r10 = i = 0

.Lrow:
    cmpq    %rdi, %r10              # while (i < n)
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = sum of A[i][j]*x[j]
    vxorpd  %ymm3, %ymm3, %ymm3     # ymm3 = sum of B[i][j]*x[j]
    xorl    %r11d, %r11d            # r11 = j = 0

.Lvec:                              # 4 columns per iteration
    cmpq    %rax, %r11              # while (j < n & -4)
    jge     .Lreduce
    vmovupd (%r8,%r11,8), %ymm4     # ymm4 = x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5    # A row, columns j..j+3
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd (%rdx,%r11,8), %ymm5    # B row, columns j..j+3
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $4, %r11
    jmp     .Lvec

.Lreduce:                           # fold the four lanes of each accumulator
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # xmm2 = horizontal sum of ymm2

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3     # xmm3 = horizontal sum of ymm3

.Lscalar:                           # remaining columns (n mod 4)
    cmpq    %rdi, %r11              # while (j < n)
    jge     .Lstore
    vmovsd  (%r8,%r11,8), %xmm4     # xmm4 = x[j]
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # xmm2 += A[i][j]*x[j]
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3     # xmm3 += B[i][j]*x[j]
    incq    %r11
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = sum_A
    vmulsd  %xmm2, %xmm0, %xmm4     # alpha * tmp[i]
    vmulsd  %xmm3, %xmm1, %xmm5     # beta * sum_B
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)     # y[i] = alpha*tmp[i] + beta*sum_B

    leaq    (%rsi,%rdi,8), %rsi     # advance A to next row (stride 8*n)
    leaq    (%rdx,%rdi,8), %rdx     # advance B to next row
    incq    %r10
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret
    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
