# void trmv(long n, const double *L, const double *x, double *y)
# y = L * x, L lower triangular (row-major, only j <= i used), AVX.
    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xorl    %r8d, %r8d          # i = 0 (row index)
    movq    %rcx, %rax          # rax = y pointer
.Lrow_loop:
    cmpq    %rdi, %r8
    jae     .Ldone              # i >= n -> finished

    # r10 = i + 1 = number of valid entries in this row
    leaq    1(%r8), %r10
    # r11 = (i+1) & ~3  -> count of entries handled by the 4-wide vector loop
    movq    %r10, %r11
    andq    $-4, %r11

    vxorps  %xmm0, %xmm0, %xmm0     # zero accumulator (clears full ymm0)

    xorl    %r9d, %r9d          # j = 0
    testq   %r11, %r11
    je      .Lscalar_prep

.Lvec_loop:
    # ymm0 += L[i][j..j+3] * x[j..j+3]
    vmulpd  (%rsi,%r9,8), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jb      .Lvec_loop

.Lscalar_prep:
    # horizontal reduction of the four partial sums in ymm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 lane 0 = (s0+s2)+(s1+s3) = full sum
                                    # (a single vhaddpd is enough; doing it twice
                                    #  doubled the sum and was the previous bug)

    # scalar tail: j = r11 .. i
    movq    %r11, %r9
.Lscalar_loop:
    cmpq    %r10, %r9
    jae     .Lstore
    vmovsd  (%rsi,%r9,8), %xmm1     # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1  # * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%rax,%r8,8)     # y[i] = sum
    leaq    (%rsi,%rdi,8), %rsi     # advance L row pointer by 8*n bytes
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
