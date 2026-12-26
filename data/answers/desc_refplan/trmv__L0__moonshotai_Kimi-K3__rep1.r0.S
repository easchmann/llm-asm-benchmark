# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L (row pointer, advanced per row), rdx = x, rcx = y
#   y[i] = sum_{j=0..i} L[i*n + j] * x[j]
# Only the lower triangle (j <= i) is ever read.

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    leaq    (,%rdi,8), %rax         # rax = 8*n = row stride in bytes
    xorl    %r8d, %r8d              # i = 0
.Lrow_loop:
    leaq    1(%r8), %r10            # r10 = i + 1 = used entries in this row
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = (i+1) & -4 = vector trip count
    vxorpd  %ymm0, %ymm0, %ymm0     # 4-lane accumulator
    xorl    %r9d, %r9d              # j = 0
    testq   %r11, %r11
    je      .Lreduce
.Lvec_loop:                         # j < r11, step 4 (never touches j > i)
    vmovupd (%rsi,%r9,8), %ymm1     # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      .Lvec_loop
.Lreduce:                           # horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Lscalar_loop:                      # remaining columns j while j <= i
    cmpq    %r8, %r9
    jg      .Lstore
    vmovsd  (%rsi,%r9,8), %xmm1     # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscalar_loop
.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum
    addq    %rax, %rsi              # advance L to the next row
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow_loop
    vzeroupper
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
