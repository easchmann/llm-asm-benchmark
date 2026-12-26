# trmv - lower triangular matrix-vector multiply
# void trmv(long n, const double *L, const double *x, double *y)
#
# System V AMD64 ABI arguments:
#   rdi = n, rsi = L (row-major, lower triangle including diagonal),
#   rdx = x, rcx = y
#
# For each row i: y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
#
# Fix vs. previous version: the scalar tail previously accumulated
# directly into %xmm0 with vfmadd231sd.  VEX-encoded *scalar* FP
# instructions zero bits [255:128] of the destination (and take
# bits [127:64] from the first source register), so every scalar
# iteration destroyed the partial sums sitting in lanes 1-3 of
# %ymm0.  The scalar tail now accumulates into a separate %xmm6
# register, which is folded in only after the horizontal reduction.

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    mov     %rsi, %r8           # r8 = pointer to current row of L
    xor     %r9, %r9            # r9 = i (row index)

.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0 # packed accumulator #1
    vxorpd  %ymm3, %ymm3, %ymm3 # packed accumulator #2 (breaks dep chain)
    vxorpd  %xmm6, %xmm6, %xmm6 # scalar remainder accumulator (lane 0 only)
    xor     %r10, %r10          # r10 = j (column index)
    lea     1(%r9), %r11        # r11 = i + 1 = length of this row

    mov     %r11, %rax
    shr     $3, %rax            # number of full 8-double blocks
    je      .Ltail4

.Lvloop:                        # process 8 doubles per iteration
    vmovupd   (%r8, %r10, 8), %ymm1
    vmovupd 32(%r8, %r10, 8), %ymm4
    vmovupd   (%rdx, %r10, 8), %ymm2
    vmovupd 32(%rdx, %r10, 8), %ymm5
    vfmadd231pd %ymm1, %ymm2, %ymm0
    vfmadd231pd %ymm4, %ymm5, %ymm3
    add     $8, %r10
    dec     %rax
    jne     .Lvloop

.Ltail4:
    vaddpd  %ymm3, %ymm0, %ymm0 # merge the two packed accumulators
    mov     %r11, %rax
    sub     %r10, %rax          # remaining elements, 0..7
    cmp     $4, %rax
    jl      .Lscalar
    vmovupd (%r8, %r10, 8), %ymm1
    vfmadd231pd (%rdx, %r10, 8), %ymm1, %ymm0
    add     $4, %r10
    sub     $4, %rax

.Lscalar:                       # remaining 0..3 elements -> accumulate in xmm6
    test    %rax, %rax
    je      .Lhsum
.Lsloop:
    vmovsd  (%r8, %r10, 8), %xmm1
    vfmadd231sd (%rdx, %r10, 8), %xmm1, %xmm6
    inc     %r10
    dec     %rax
    jne     .Lsloop

.Lhsum:                         # horizontal sum of ymm0 -> lane 0 of xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm0, %xmm0 # fold in scalar remainder
    vmovsd  %xmm0, (%rcx, %r9, 8)   # y[i] = dot product

    lea     (%r8, %rdi, 8), %r8 # advance L pointer by n elements (next row)
    inc     %r9
    cmp     %rdi, %r9
    jb      .Lrow

    vzeroupper
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
