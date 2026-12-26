    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# Registers:
#   rdi      = n (never modified)
#   rsi      = pointer to the beginning of the current row of L
#   rdx      = x
#   rcx      = y
#   r8       = i (row index)
#   r9       = j (column index)
#   r10      = i + 1 (number of valid entries in the row)
#   r11      = (i + 1) & -4 (length of the vectorized part)
#   ymm0     = 4 partial sums, ymm1/ymm2 temporaries
#   xmm0     = scalar accumulator (after horizontal reduction)

trmv:
    xorl    %r8d, %r8d              # i = 0

.Lrow:
    cmpq    %rdi, %r8               # while (i < n)
    jge     .Ldone

    leaq    1(%r8), %r10            # r10 = i + 1
    movq    %r10, %r11
    andq    $-4, %r11               # r11 = floor((i+1)/4)*4  (<= i+1)

    vpxor   %ymm0, %ymm0, %ymm0     # clear the 4-lane accumulator
    xorl    %r9d, %r9d              # j = 0

    cmpq    %r11, %r9
    jge     .Lreduce                 # row too short for a full vector

    .p2align 4
.Lvloop:                            # j = 0,4,... < r11
    vmovupd (%rsi,%r9,8), %ymm1     # L[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2     # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      .Lvloop

.Lreduce:                           # horizontal sum of the 4 lanes -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1   # [a2, a3]
    vaddpd  %xmm1, %xmm0, %xmm0     # [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1   # [a1+a3, a1+a3]
    vaddsd  %xmm1, %xmm0, %xmm0     # a0+a1+a2+a3

    cmpq    %r10, %r11
    jge     .Lstore                  # no scalar remainder -> skip

    .p2align 4
.Lsloop:                            # j = r11 .. i  (at most 3 iterations)
    movsd   (%rsi,%r9,8), %xmm1     # L[i][j]
    mulsd   (%rdx,%r9,8), %xmm1     # * x[j]
    addsd   %xmm1, %xmm0
    addq    $1, %r9
    cmpq    %r10, %r9
    jl      .Lsloop

.Lstore:
    movsd   %xmm0, (%rcx,%r8,8)     # y[i] = sum
    leaq    (%rsi,%rdi,8), %rsi     # advance to row i+1 (row length = n elements)
    addq    $1, %r8                 # ++i
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
