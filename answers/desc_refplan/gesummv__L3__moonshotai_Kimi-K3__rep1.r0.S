    .text
    .globl  gesummv
    .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# rdi = n, xmm0 = alpha, xmm1 = beta
# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
    movq    %rdi, %rax
    andq    $-4, %rax                   # rax = n & -4 (multiple-of-4 column count)
    xorl    %r10d, %r10d                # r10 = i = 0

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2         # ymm2: sums for A row
    vxorpd  %ymm3, %ymm3, %ymm3         # ymm3: sums for B row
    xorl    %r11d, %r11d                # r11 = j = 0

.Lvec:
    cmpq    %rax, %r11                  # while (j < n & -4)
    jge     .Lreduce
    vmovupd (%r8,%r11,8), %ymm4         # x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5        # A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd (%rdx,%r11,8), %ymm5        # B[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $4, %r11
    jmp     .Lvec

.Lreduce:
    vextractf128 $1, %ymm2, %xmm4       # horizontal sum of A accumulators
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2         # xmm2[0] = sum of all 4 lanes
    vextractf128 $1, %ymm3, %xmm4       # horizontal sum of B accumulators
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3         # xmm3[0] = sum of all 4 lanes

.Lscalar:
    cmpq    %rdi, %r11                  # while (j < n)
    jge     .Lstore
    vmovsd  (%r8,%r11,8), %xmm4         # x[j]
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5 # A[i][j] * x[j]
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm5 # B[i][j] * x[j]
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %r11
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm2, (%rcx,%r10,8)        # tmp[i] = A row sum
    vmulsd  %xmm0, %xmm2, %xmm2         # alpha * (A row sum)
    vmulsd  %xmm1, %xmm3, %xmm3         # beta  * (B row sum)
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)         # y[i] = alpha*A.x + beta*B.x
    leaq    (%rsi,%rdi,8), %rsi         # next row of A (advance 8*n bytes)
    leaq    (%rdx,%rdi,8), %rdx         # next row of B
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

    vzeroupper
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
