    .text
    .globl  gesummv
    .type   gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#   rdi  = n
#   xmm0 = alpha, xmm1 = beta
#   rsi  = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#   r10  = i, r11 = j, rax = n & -4
#   rsi/rdx point at the current row of A/B and advance by 8*n per row.
gesummv:
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n & -4: columns covered by the AVX loop

    xorq    %r10, %r10             # i = 0
.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2    # accumulator for dot(A row, x)
    vxorpd  %ymm3, %ymm3, %ymm3    # accumulator for dot(B row, x)

    xorq    %r11, %r11             # j = 0
.Lvec_loop:
    cmpq    %rax, %r11
    jae     .Lvec_done
    vmovupd (%r8,%r11,8), %ymm4    # x[j..j+3]
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2    # += A[i][j..j+3] * x[j..j+3]
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3    # += B[i][j..j+3] * x[j..j+3]
    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
    # reduce ymm2 (4 doubles) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    # reduce ymm3 (4 doubles) to scalar in xmm3
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

.Lscalar_loop:                      # remaining columns (n % 4 of them)
    cmpq    %rdi, %r11
    jae     .Lscalar_done
    vmovsd  (%rsi,%r11,8), %xmm4
    vmulsd  (%r8,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%rdx,%r11,8), %xmm5
    vmulsd  (%r8,%r11,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    vmovsd  %xmm2, (%rcx,%r10,8)   # tmp[i] = sum_A
    vmulsd  %xmm0, %xmm2, %xmm4    # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm5    # beta  * sum_B
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)    # y[i] = alpha*tmp[i] + beta*sum_B

    leaq    (%rsi,%rdi,8), %rsi    # next row of A (+= 8*n)
    leaq    (%rdx,%rdi,8), %rdx    # next row of B (+= 8*n)
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

    vzeroupper
    ret
    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
