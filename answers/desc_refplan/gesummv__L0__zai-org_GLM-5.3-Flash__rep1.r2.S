# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64: n   -> %rdi      alpha -> %xmm0   beta -> %xmm1
#                 A   -> %rsi      B     -> %rdx    tmp  -> %rcx
#                 x   -> %r8       y     -> %r9
#
# Only caller-saved registers are used.

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    # rax = n & -4  -> number of columns handled by the vector loop
    movq   %rdi, %rax
    andq   $-4, %rax

    xorl   %r10d, %r10d             # r10 = i = 0

.Lrow_loop:
    vxorpd %ymm2, %ymm2, %ymm2      # accumulator for A row * x
    vxorpd %ymm3, %ymm3, %ymm3      # accumulator for B row * x
    xorl   %r11d, %r11d             # r11 = j = 0

.Lvec_loop:
    cmpq   %rax, %r11
    jae    .Lvec_done
    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # accA += A[i][j..j+3] * x[j..j+3]
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3     # accB += B[i][j..j+3] * x[j..j+3]
    addq   $4, %r11
    jmp    .Lvec_loop

.Lvec_done:
    # Reduce 4 lanes -> 2 -> 1 (sum of all four lanes in lane 0),
    # without vhaddpd (assembler operand-count problems).
    # xmm2 = (accA[0]+accA[2], accA[1]+accA[3])
    vextractf128 $0x1, %ymm2, %xmm5
    vaddpd %xmm5, %xmm2, %xmm2
    # swap the two remaining lanes into xmm4
    vpermilpd $0x1, %xmm2, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2      # xmm2 lane0 = full A-row sum

    # same reduction for the B accumulator
    vextractf128 $0x1, %ymm3, %xmm5
    vaddpd %xmm5, %xmm3, %xmm3
    vpermilpd $0x1, %xmm3, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3      # xmm3 lane0 = full B-row sum

.Ltail_loop:
    cmpq   %rdi, %r11               # j < n ?
    jae    .Ltail_done
    vmovsd  (%r8,%r11,8), %xmm4     # x[j]
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # accA += A[i][j] * x[j]
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3     # accB += B[i][j] * x[j]
    addq   $1, %r11
    jmp    .Ltail_loop

.Ltail_done:
    vmulsd %xmm2, %xmm0, %xmm4      # alpha * (sum of A row * x)
    vmulsd %xmm3, %xmm1, %xmm5      # beta  * (sum of B row * x)
    vaddsd %xmm5, %xmm4, %xmm4      # y[i] = alpha*A + beta*B

    vmovsd %xmm2, (%rcx)            # tmp[i] = sum of A row * x
    vmovsd %xmm4, (%r9)             # y[i]

    # Advance row pointers by one row (8*n bytes)
    leaq   (%rsi,%rdi,8), %rsi
    leaq   (%rdx,%rdi,8), %rdx
    addq   $8, %rcx
    addq   $8, %r9

    addq   $1, %r10
    cmpq   %rdi, %r10
    jb     .Lrow_loop

    vzeroupper
    ret
    .size gesummv, .-gesummv
