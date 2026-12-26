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
#   %ymm0 = row accumulator (4 doubles)
#   %ymm1, %ymm2, %xmm1, %xmm2 = temporaries

    .text
    .globl trmv
trmv:
    mov     %rdi, %rax                    # rax = n (kept for row-end / loop bound)
    xor     %r8d, %r8d                    # i = 0

.Lrow_loop:
    mov     %rsi, %r10                    # r10 = &L[i][0]
    mov     %rdx, %r11                    # r11 = &x[0]
    lea     1(%r8), %r9                   # elements in this row = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0           # accumulator = 0.0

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

    # Scalar part: remaining 0..3 elements
.Lscalar_tail:
    test    %r9, %r9
    jz      .Lsum
.Lscl_loop:
    vmovsd  (%r10), %xmm1
    vmulsd  (%r11), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %r10
    add     $8, %r11
    dec     %r9
    jnz     .Lscl_loop

    # Horizontal sum of the 4-lane accumulator and store into y[i]
.Lsum:
    vextractf128 $1, %ymm0, %xmm1         # xmm1 = { a2, a3 }
    vaddpd  %xmm1, %xmm0, %xmm0           # xmm0 = { a0+a2, a1+a3 }
    vhaddpd %xmm0, %xmm0, %xmm0           # low double = total row sum
    vmovsd  %xmm0, (%rcx)                 # y[i] = row sum
    add     $8, %rcx

    # Advance to next row
    inc     %r8
    lea     (%rsi,%rdi,8), %rsi           # row pointer += n (8 bytes per double)
    cmp     %rax, %r8
    jb      .Lrow_loop

    vzeroupper
    ret
