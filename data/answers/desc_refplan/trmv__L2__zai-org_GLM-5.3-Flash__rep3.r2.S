# void trmv(long n, const double *L, const double *x, double *y)
# y = L*x, where L is an n x n lower triangular matrix, row-major:
# element (i,j) at L[i*n + j]; only j <= i is read.
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX (no AVX-512).

    .text
    .globl  trmv
    .type   trmv, @function
    .p2align 4
trmv:
    # args: n = %rdi, L = %rsi, x = %rdx, y = %rcx
    movq    %rdi, %rax
    shlq    $3, %rax                 # %rax = 8*n : row stride of L in bytes
    xorl    %r8d, %r8d               # %r8 = i (row index); %rdi keeps n

.Lrow:
    leaq    1(%r8), %r10             # %r10 = i + 1 (entries of row i to use)
    movq    %r10, %r11
    andq    $-4, %r11                # %r11 = largest multiple of 4 <= i+1

    vxorpd  %ymm0, %ymm0, %ymm0      # accumulator for 4 lane partial sums
    xorl    %r9d, %r9d               # %r9 = j (column index)

.Lvec:
    cmpq    %r11, %r9
    jae     .Lreduce
    vmovupd (%rdx,%r9,8), %ymm2      # x[j..j+3]
    vmulpd  (%rsi,%r9,8), %ymm2, %ymm1   # L[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvec

.Lreduce:
    vhaddpd %ymm0, %ymm0, %ymm0      # lanes become (l0+l1, l2+l3, l0+l1, l2+l3)
    vextractf128 $1, %ymm0, %xmm1    # %xmm1 low = l2+l3
    vxorpd  %xmm2, %xmm2, %xmm2      # scalar tail accumulator

.Ltail:
    cmpq    %r10, %r9
    jae     .Lstore                  # j > i -> tail done
    vmovsd  (%rsi,%r9,8), %xmm3      # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm3, %xmm3   # * x[j]
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %r9
    jmp     .Ltail

.Lstore:
    vaddsd  %xmm1, %xmm2, %xmm2      # scalar tail + high pair (l2+l3)
    vaddsd  %xmm0, %xmm2, %xmm0      # + low pair (l0+l1); result in %xmm0 low
    vmovsd  %xmm0, (%rcx,%r8,8)      # y[i] = sum

    addq    %rax, %rsi               # advance row pointer by 8*n bytes
    incq    %r8
    cmpq    %r8, %rdi                # i < n ?
    ja      .Lrow

    vzeroupper
    ret

    .size   trmv, .-trmv
