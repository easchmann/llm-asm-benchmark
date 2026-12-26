    .text
    .globl  trmv
    .type   trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L (advanced row by row), rdx = x, rcx = y
#   r8 = i, r9 = j, r10 = i+1, r11 = (i+1) & -4, rax = row stride 8*n
#   ymm0 = accumulator, ymm1/xmm1 = temporary
trmv:
    leaq    (,%rdi,8), %rax         # row stride = 8*n bytes
    xorq    %r8, %r8                # i = 0
.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone                  # while (i < n)
    leaq    1(%r8), %r10            # r10 = i + 1  (entries used in this row)
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = (i+1) rounded down to multiple of 4
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0
    xorq    %r9, %r9                # j = 0
.Lvec:
    cmpq    %r11, %r9
    jge     .Lvecdone               # while (j < r11)
    vmovupd (%rsi,%r9,8), %ymm1     # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvec
.Lvecdone:
    # horizontal sum of ymm0 into low double o xf xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Lscalar:
    cmpq    %r10, %r9
    jge     .Lscalardone            # while (j <= i, i.e. j < i+1)
    vmovsd  (%rsi,%r9,8), %xmm1     # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r9
    jmp     .Lscalar
.Lscalardone:
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum
    addq    %rax, %rsi              # advance to next row of L
    addq    $1, %r8
    jmp     .Lrow
.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
