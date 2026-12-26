# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i*n + j] * x[j]   (row-major, lower triangle)
#
# System V AMD64 inputs:
#   rdi = n
#   rsi = L
#   rdx = x
#   rcx = y
#
# Register usage (all caller-saved, nothing to save):
#   rdi  outer loop counter (rows remaining)
#   rsi  pointer to start of current L row (advanced by 8*n bytes per row)
#   rdx  x base pointer (never modified; used with scaled-index addressing)
#   rcx  pointer to current y element (advanced by 8 per row)
#   r11  n*8, row stride in bytes (loop-invariant)
#   r8   current row length in elements (i+1)
#   r9   vector loop limit for current row: r8 & ~3
#   r10  j index in elements (scaled by 8 for byte offsets)
#   rax  scratch for the unroll-bound test
#   ymm0, ymm1  vector accumulators
#   ymm2, ymm3  load/product temporaries
#   xmm0        scalar accumulator / final result
#   xmm1        tail/reduction temporary
#
# No stack frame, no calls.

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    movq    %rdi, %r11
    shlq    $3, %r11            # r11 = n * 8 bytes (row stride of L)
    movl    $1, %r8d            # row 0 has 1 valid element

.Louter:
    xorl    %r10d, %r10d        # j = 0
    movq    %r8, %r9
    andq    $-4, %r9            # r9 = row length rounded down to a multiple of 4
    vxorps  %ymm0, %ymm0, %ymm0 # accumulator A
    vxorps  %ymm1, %ymm1, %ymm1 # accumulator B

    # Vector loop, unrolled by two 4-double blocks (8 elements).
    # Each block only runs when it fits entirely below r9 <= row length,
    # so no loads ever cross past the end of the row.
.Lvec8:
    leaq    8(%r10), %rax
    cmpq    %r9, %rax
    ja      .Lvec1
    vmovupd (%rsi,%r10,8), %ymm2        # L[i][j..j+3]
    vmovupd (%rdx,%r10,8), %ymm3        # x[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rsi,%r10,8), %ymm2      # L[i][j+4..j+7]
    vmovupd 32(%rdx,%r10,8), %ymm3      # x[j+4..j+7]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $8, %r10
    jmp     .Lvec8

    # One leftover 4-double block (r9 is a multiple of 4 and r10 a multiple
    # of 8 here, so this executes at most once and is fully in bounds).
.Lvec1:
    cmpq    %r9, %r10
    jae     .Lred
    vmovupd (%rsi,%r10,8), %ymm2
    vmovupd (%rdx,%r10,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Lvec8

    # Horizontal reduction of the two 256-bit accumulators into xmm0.
.Lred:
    vaddpd      %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vpermilpd   $1, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

    # Scalar tail: 0..3 remaining elements of the row.
.Ltail:
    cmpq    %r8, %r10
    jae     .Lstore
    vmovsd  (%rsi,%r10,8), %xmm1
    vmulsd  (%rdx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx)               # y[i] = partial dot product (written once)

    # Advance to the next row: L row start by 8*n bytes, y by 8 bytes,
    # row length grows by 1, one fewer row to do.
    addq    %r11, %rsi
    addq    $8, %rcx
    incq    %r8
    decq    %rdi
    jne     .Louter
    ret
    .size   trmv, .-trmv
