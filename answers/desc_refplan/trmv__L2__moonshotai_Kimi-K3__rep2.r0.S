    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L (row pointer, advanced per row), rdx = x, rcx = y
#   r8  = i (row index)
#   r9  = j (column index)
#   r10 = i + 1   (number of used entries in row i: columns 0..i)
#   r11 = r10 & -4 (count of columns handled by the 4-wide vector loop)
#   ymm0 = 4-lane accumulator, ymm1 = temporary

trmv:
    xorl    %r8d, %r8d              # i = 0

.Lrow:
    cmpq    %rdi, %r8               # while (i < n)
    jge     .Ldone

    leaq    1(%r8), %r10            # r10 = i + 1
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = (i + 1) & -4

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = {0,0,0,0}
    xorl    %r9d, %r9d              # j = 0

.Lvec:
    cmpq    %r11, %r9               # while (j < r11)
    jge     .Lreduce
    vmovupd (%rsi,%r9,8), %ymm1     # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvec

.Lreduce:                           # horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # {a0+a2, a1+a3}
    vhaddpd %xmm0, %xmm0, %xmm0     # low lane = a0+a1+a2+a3

.Lscalar:
    cmpq    %r10, %r9               # while (j < i + 1)
    jge     .Lstore
    vmovsd  (%rsi,%r9,8), %xmm1     # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum
    leaq    (%rsi,%rdi,8), %rsi     # advance to next row of L (8*n bytes)
    incq    %r8
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
