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
#   r10  j index in elements (byte offsets are j*8)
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
    mov     r11, rdi
    shl     r11, 3              # r11 = n * 8 bytes (row stride of L)
    mov     r8d, 1              # row 0 has 1 valid element

.Louter:
    xor     r10d, r10d          # j = 0
    mov     r9, r8
    and     r9, -4              # r9 = row length rounded down to a multiple of 4
    vxorps  ymm0, ymm0, ymm0    # accumulator A
    vxorps  ymm1, ymm1, ymm1    # accumulator B

    # Vector loop, unrolled by two 4-double blocks (8 elements).
    # Each block only runs when it fits entirely below r9 <= row length,
    # so no loads ever cross past the end of the row.
.Lvec8:
    lea     rax, [r10 + 8]
    cmp     rax, r9
    ja      .Lvec1
    vmovupd ymm2, [rsi + r10*8]         # L[i][j..j+3]
    vmovupd ymm3, [rdx + r10*8]         # x[j..j+3]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2
    vmovupd ymm2, [rsi + r10*8 + 32]    # L[i][j+4..j+7]
    vmovupd ymm3, [rdx + r10*8 + 32]    # x[j+4..j+7]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm1, ymm1, ymm2
    add     r10, 8
    jmp     .Lvec8

    # One leftover 4-double block (r9 is a multiple of 4 and r10 a multiple
    # of 8 here, so this executes at most once and is fully in bounds).
.Lvec1:
    cmp     r10, r9
    jae     .Lred
    vmovupd ymm2, [rsi + r10*8]
    vmovupd ymm3, [rdx + r10*8]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2
    add     r10, 4
    jmp     .Lvec8

    # Horizontal reduction of the two 256-bit accumulators into xmm0.
.Lred:
    vaddpd      ymm0, ymm0, ymm1
    vextractf128 xmm1, ymm0, 1
    vaddpd      xmm0, xmm0, xmm1
    vpermilpd   xmm1, xmm0, 1
    vaddsd      xmm0, xmm0, xmm1

    # Scalar tail: 0..3 remaining elements of the row.
.Ltail:
    cmp     r10, r8
    jae     .Lstore
    vmovsd  xmm1, [rsi + r10*8]
    vmulsd  xmm1, xmm1, [rdx + r10*8]
    vaddsd  xmm0, xmm0, xmm1
    inc     r10
    jmp     .Ltail

.Lstore:
    vmovsd  [rcx], xmm0         # y[i] = partial dot product (written once)

    # Advance to the next row: L row start by 8*n bytes, y by 8 bytes,
    # row length grows by 1, one fewer row to do.
    add     rsi, r11
    add     rcx, 8
    inc     r8
    dec     rdi
    jne     .Louter
    ret
    .size   trmv, .-trmv
