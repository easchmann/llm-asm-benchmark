    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#   r8  = i (row index)
#   r9  = j (column index)
#   r10 = i + 1 (used entries in row i)
#   r11 = r10 & -4 (vector-part bound)
#   ymm0 = accumulator, ymm1/xmm1 = temporary
#   rsi advances to the next row by 8*n bytes each iteration

trmv:
    xorl    %r8d, %r8d              # i = 0
    testq   %rdi, %rdi
    jle     .Ldone                  # (n >= 1 per contract; safe anyway)

.Lrow:
    leaq    1(%r8), %r10            # r10 = i + 1
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = (i+1) rounded down to multiple of 4

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0
    xorl    %r9d, %r9d              # j = 0

    cmpq    %r11, %r9
    jae     .Lreduce                # fewer than 4 vector entries

.Lvec:                              # while j < r11: ymm0 += L[i][j..j+3] * x[j..j+3]
    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jb      .Lvec

.Lreduce:                           # horizontal sum of ymm0 into xmm0 (low lane)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    # r9 == r11 here: continue scalar part from there

.Lscalar:                           # while j <= i: sum += L[i][j] * x[j]
    cmpq    %r8, %r9
    ja      .Lstore
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum
    leaq    (%rsi,%rdi,8), %rsi     # advance L to next row
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
