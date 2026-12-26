# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes: y = alpha * (A*x) + beta * (B*x)
#
# Strategy: for every row i, compute both dot products
#   dotA = sum_j A[i][j]*x[j]     and     dotB = sum_j B[i][j]*x[j]
# in a single pass over the columns (4 doubles at a time with AVX/FMA,
# scalar remainder for n % 4 columns), then store
#   y[i] = alpha*dotA + beta*dotB.
# tmp is not needed by this scheme and is simply ignored.
#
# System V AMD64 argument registers:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#   rcx = tmp, r8 = x, r9 = y
#
# GNU assembler, AT&T syntax.

    .text
    .globl gesummv

gesummv:
    # rcx = (n & ~3) * 8  -> number of bytes covered by full 4-wide blocks
    mov     rcx, rdi
    and     rcx, -4
    shl     rcx, 3

    mov     r11, rsi            # r11 = current row of A (starts at A)
    xor     r10d, r10d          # i = 0

.row_loop:
    vxorpd  ymm2, ymm2, ymm2    # vector accumulator for dotA
    vxorpd  ymm3, ymm3, ymm3    # vector accumulator for dotB
    vxorpd  xmm6, xmm6, xmm6    # scalar accumulator for dotA (tail)
    vxorpd  xmm7, xmm7, xmm7    # scalar accumulator for dotB (tail)
    xor     eax, eax            # byte offset j*8 into the row / x

.vec_loop:
    cmp     rax, rcx
    jae     .tail
    vmovups ymm4, [r8 + rax]        # x[j..j+3]
    vmovupd ymm5, [r11 + rax]       # A[i][j..j+3]
    vfmadd231pd ymm2, ymm5, ymm4    # accA += A_row * x
    vmovupd ymm5, [rdx + rax]       # B[i][j..j+3]
    vfmadd231pd ymm3, ymm5, ymm4    # accB += B_row * x
    add     rax, 32
    jmp     .vec_loop

.tail:
    # rsi is free here (r11 already holds the A row pointer)
    mov     rsi, rdi
    and     rsi, 3
    je      .reduce
.tail_loop:
    vmovsd  xmm4, [r11 + rax]       # A[i][j]
    vmulsd  xmm4, xmm4, [r8 + rax]  # * x[j]
    vaddsd  xmm6, xmm6, xmm4
    vmovsd  xmm5, [rdx + rax]       # B[i][j]
    vmulsd  xmm5, xmm5, [r8 + rax]  # * x[j]
    vaddsd  xmm7, xmm7, xmm5
    add     rax, 8
    dec     rsi
    jnz     .tail_loop

.reduce:
    # horizontal sum of vector dotA + scalar tail, times alpha
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm4, xmm4, xmm2
    vhaddpd xmm4, xmm4, xmm4        # lane 0 = full vector sum
    vaddsd  xmm4, xmm4, xmm6        # add scalar tail
    vmulsd  xmm4, xmm4, xmm0        # alpha * dotA

    # horizontal sum of vector dotB + scalar tail, times beta
    vextractf128 xmm5, ymm3, 1
    vaddpd  xmm5, xmm5, xmm3
    vhaddpd xmm5, xmm5, xmm5
    vaddsd  xmm5, xmm5, xmm7
    vmulsd  xmm5, xmm5, xmm1        # beta * dotB

    vaddsd  xmm4, xmm4, xmm5
    vmovsd  [r9 + r10*8], xmm4      # y[i]

    # advance row pointers for A and B by one row (n doubles each)
    lea     r11, [r11 + rdi*8]
    lea     rdx, [rdx + rdi*8]
    inc     r10
    cmp     r10, rdi
    jb      .row_loop

    ret
