# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i][j] * x[j]  (lower triangular, row-major).
#
# System V AMD64 ABI:
#   %rdi = n
#   %rsi = L   (n x n row-major, only j <= i entries are valid)
#   %rdx = x
#   %rcx = y   (output only, initially undefined)
#
# Register usage (all caller-saved, no calls made):
#   %rax = n (saved)
#   %r8  = row index i
#   %r9  = number of elements remaining in current row
#   %r10 = running pointer into current row of L
#   %r11 = running pointer into x
#   %ymm0 = vector accumulator (4 doubles)
#   %xmm3 = scalar-tail accumulator (kept separate so that the VEX.128
#           scalar instructions never zero the upper lanes of %ymm0)

    .text
    .globl trmv
trmv:
    mov     %rdi, %rax                    # rax = n (kept for row-end / loop bound)
    xor     %r8d, %r8d                    # i = 0

.Lrow_loop:
    mov     %rsi, %r10                    # r10 = &L[i][0]
    mov     %rdx, %r11                    # r11 = &x[0]
    lea     1(%r8), %r9                   # elements in this row = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0           # vector accumulator = 0.0

    # Vector part: process 4 doubles at a time
.Lvec_loop:
    cmp     $4, %r9
    jb      .Lscalar_tail
    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %r10
    add     $32, %r11
    sub     $4, %r9
    jmp     .Lvec_loop

    # Scalar part: remaining 0..3 elements.
    # IMPORTANT: accumulate into %xmm3, NOT %xmm0. A VEX.128 instruction
    # writing %xmm0 (e.g. vaddsd) would zero ymm0[255:128] and destroy the
    # two high partial sums needed by the horizontal reduction below.
.Lscalar_tail:
    test    %r9, %r9
    jz      .Lsum
    vxorpd  %xmm3, %xmm3, %xmm3           # scalar accumulator = 0.0
.Lscl_loop:
    vmovsd  (%r10), %xmm1
    vmulsd  (%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    add     $8, %r10
    add     $8, %r11
    dec     %r9
    jnz     .Lscl_loop

    # Horizontal sum of the 4-lane accumulator plus the scalar tail
.Lsum:
    vextractf128 $1, %ymm0, %xmm1         # xmm1 = { s2, s3 }
    vaddpd  %xmm1, %xmm0, %xmm0           # xmm0 = { s0+s2, s1+s3 }
    vhaddpd %xmm0, %xmm0, %xmm0           # low double = s0+s1+s2+s3
    vaddsd  %xmm3, %xmm0, %xmm0           # add scalar-tail contribution
    vmovsd  %xmm0, (%rcx)                 # y[i] = row sum
    add     $8, %rcx

    # Advance to next row
    inc     %r8
    lea     (%rsi,%rdi,8), %rsi           # row pointer += n (8 bytes per double)
    cmp     %rax, %r8
    jb      .Lrow_loop

    vzeroupper
    ret
