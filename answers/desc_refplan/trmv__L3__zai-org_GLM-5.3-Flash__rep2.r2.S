# void trmv(long n, const double *L, const double *x, double *y)
# y = L * x, where L is row-major n x n, only the lower triangle (j <= i)
# is valid; entries above the diagonal are arbitrary and must be ignored.
# GNU assembler (AT&T syntax), System V AMD64, Linux.
#
# %rdi = n, %rsi = L, %rdx = x, %rcx = y
# %r8  = row index i
# %r9  = column index j (scratch)
# %r10 = i + 1 (number of valid entries in row i)
# %r11 = (i + 1) & ~3 (length of the vectorized part, multiple of 4)
# %ymm0 = vector accumulator, %ymm1/%ymm2 = temps
# %xmm3 = scalar accumulator (row total)
# Only caller-saved registers are used.

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    xorl    %r8d, %r8d              # i = 0

.Lrow_loop:
    vxorps  %ymm0, %ymm0, %ymm0     # clear vector accumulator
    vxorps  %xmm3, %xmm3, %xmm3     # row total = 0

    leaq    1(%r8), %r10            # r10 = i + 1
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = (i + 1) & ~3

    xorl    %r9d, %r9d              # j = 0

.Lvec_loop:
    cmpq    %r11, %r9
    jae     .Lreduce
    vmovupd (%rsi,%r9,8), %ymm1     # L[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2     # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvec_loop

.Lreduce:
    # %ymm0 lanes: [l0, l1, l2, l3]. Reduce to a scalar in %xmm0 lane 0:
    # after vextractf128 + vaddpd:  xmm0 = [l0+l2, l1+l3]
    # one vhaddpd:                  xmm0 = [l0+l1+l2+l3, l0+l1+l2+l3]
    # (a second vhaddpd would double the sum -- that was the bug)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3     # fold into row total

    # scalar tail: j from r11 while j < i + 1
    movq    %r11, %r9
.Lscalar_loop:
    cmpq    %r10, %r9
    jae     .Lstore
    vmovsd  (%rsi,%r9,8), %xmm0     # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm0, %xmm0   # * x[j]
    vaddsd  %xmm0, %xmm3, %xmm3
    incq    %r9
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm3, (%rcx,%r8,8)     # y[i] = row total
    leaq    (%rsi,%rdi,8), %rsi     # advance row pointer by 8*n bytes
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow_loop

    vzeroupper
    ret
    .size   trmv, .-trmv
