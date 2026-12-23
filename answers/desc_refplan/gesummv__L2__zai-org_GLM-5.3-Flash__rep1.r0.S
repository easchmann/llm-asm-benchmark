# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes y = alpha*A*x + beta*B*x, using tmp as A*x scratch.
# A and B are n x n row-major; tmp, x, y have n elements each.
#
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX (no FMA, no AVX-512).

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    # Arguments on entry:
    #   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
    #   rcx = tmp, r8 = x, r9 = y
    mov     %rdi, %rax
    and     $-4, %rax           # rax = n & -4  (largest multiple of 4 <= n)
    xor     %r10d, %r10d        # r10 = i = 0

.Louter:                        # for each row i
    vpxor   %xmm2, %xmm2, %xmm2     # ymm2 = partial sum for A (4 lanes)
    vpxor   %xmm3, %xmm3, %xmm3     # ymm3 = partial sum for B (4 lanes)
    xor     %r11d, %r11d        # r11 = j = 0
    cmp     %rax, %r11
    jae     .Lscalar            # skip vector part if n < 4

.Lvec:                          # vector part: j in [0, rax), step 4
    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5    # A[i][j..j+3]
    vmulps  %ymm4, %ymm5, %ymm5
    vaddps  %ymm5, %ymm2, %ymm2
    vmovupd (%rdx,%r11,8), %ymm5    # B[i][j..j+3]
    vmulps  %ymm4, %ymm5, %ymm5
    vaddps  %ymm5, %ymm3, %ymm3
    add     $4, %r11
    cmp     %rax, %r11
    jb      .Lvec

.Lscalar:
    # Reduce the 4-lane accumulators to scalars in the low 64 bits.
    vhaddps %ymm2, %ymm2, %ymm2
    vhaddps %ymm2, %ymm2, %ymm2
    vhaddps %ymm3, %ymm3, %ymm3
    vhaddps %ymm3, %ymm3, %ymm3

.Lscloop:                       # scalar part: j in [rax, n)
    cmp     %rdi, %r11
    jae     .Lstore
    vmovsd  (%r8,%r11,8), %xmm4     # x[j]
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm4   # A[i][j] * x[j]
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm4   # B[i][j] * x[j]
    vaddsd  %xmm4, %xmm3, %xmm3
    inc     %r11
    jmp     .Lscloop

.Lstore:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = sum_A
    vmulsd  %xmm1, %xmm2, %xmm5     # alpha * sum_A
    vmulsd  %xmm1, %xmm3, %xmm4     # beta  * sum_B
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r9,%r10,8)     # y[i]

    # Advance row pointers A and B by 8*n bytes (n preserved in rdi).
    mov     %rdi, %r11
    shl     $3, %r11
    add     %r11, %rsi
    add     %r11, %rdx
    inc     %r10
    cmp     %rdi, %r10
    jb      .Louter

    vzeroupper
    ret
    .size   gesummv, .-gesummv
