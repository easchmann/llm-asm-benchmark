# trmv — lower-triangular matrix-vector multiply:  y = L * x
#
# void trmv(long n, const double *L, const double *x, double *y)
#
#   RDI = n, RSI = L (row-major, only j <= i is meaningful),
#   RDX = x, RCX = y (output only).
#
# Row i computes the dot product of L[i, 0..i] with x[0..i].
# Per row: 256-bit AVX main loop over count & ~3 elements, a horizontal
# reduction, then a scalar remainder of count mod 4 elements.  The row
# pointer is advanced incrementally by n*8 bytes, so no per-row multiply
# and no full n*n product is ever formed.  Only caller-saved registers
# are used: no stack frame.  AT&T syntax, System V AMD64 ABI.

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    .cfi_startproc
    testq   %rdi, %rdi
    jle     .Lret                   # safety guard (contract: n >= 1)

    xorl    %r8d, %r8d              # R8  = i = 0
    movq    %rsi, %r9               # R9  = &L[0][0] (current row pointer)

.Louter:                            # ---- one row per iteration -----------
    leaq    1(%r8), %r11            # R11 = count = i + 1
    movq    %r11, %rax
    andq    $-4, %rax               # RAX = vcnt = count rounded down to /4
    xorl    %r10d, %r10d            # R10 = j = 0
    vxorpd  %ymm0, %ymm0, %ymm0     # 4-lane accumulator = 0.0

    cmpq    %rax, %r10              # vector phase: while (j < vcnt)
    jae     .Lreduce
.Lvec:
    vmovupd (%r9,%r10,8), %ymm1     # L[i][j..j+3]
    vmulpd  (%rdx,%r10,8), %ymm1, %ymm1   # * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    cmpq    %rax, %r10
    jb      .Lvec

.Lreduce:                           # ymm0 -> scalar sum in xmm0[63:0]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # two 64-bit partial sums
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1[63:0] = xmm0[127:64]
    vaddsd  %xmm1, %xmm0, %xmm0     # low lane = total of vector phase

.Lscalar:                           # remainder: while (j < count)
    cmpq    %r11, %r10              # (runs count mod 4 times, 0..3)
    jae     .Lstore
    vmovsd  (%r9,%r10,8), %xmm1     # L[i][j]
    vmulsd  (%rdx,%r10,8), %xmm1, %xmm1   # * x[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = row dot product
    incq    %r8                     # i++
    leaq    (%r9,%rdi,8), %r9       # advance row pointer by n doubles
    cmpq    %rdi, %r8
    jb      .Louter

.Lret:
    vzeroupper                      # avoid AVX->SSE transition penalty
    ret
    .cfi_endproc
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
