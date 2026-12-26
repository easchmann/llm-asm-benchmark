    .text
    .globl  trmv
    .type   trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L (used as current-row pointer), rdx = x, rcx = y
#   r8 = i, r9 = j, r10 = i+1, r11 = (i+1) & -4, rax = 8*n (row stride)
#   ymm0 = 4-lane accumulator, ymm1 = temporary
trmv:
    leaq    (,%rdi,8), %rax         # rax = 8*n = row stride in bytes
    xorl    %r8d, %r8d              # i = 0
.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone                  # while (i < n)
    leaq    1(%r8), %r10            # r10 = i+1 = used entries in row i
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = count handled by the vector loop
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0
    xorl    %r9d, %r9d              # j = 0
.Lvec:
    cmpq    %r11, %r9
    jge     .Lvecend                # while (j < (i+1) & -4)
    vmovupd (%rsi,%r9,8), %ymm1     # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Lvec
.Lvecend:
    vextractf128 $1, %ymm0, %xmm1   # fold 256 bits down to 128
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # fold to a scalar in the low double
.Lscalar:
    cmpq    %r10, %r9
    jge     .Lstore                 # while (j <= i)
    vmovsd  (%rsi,%r9,8), %xmm1     # L[i][j]
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscalar
.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum
    addq    %rax, %rsi              # advance L pointer to the next row
    incq    %r8
    jmp     .Lrow
.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
