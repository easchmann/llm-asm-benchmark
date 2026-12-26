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
#   %rdi = n, %xmm0 = alpha, %xmm1 = beta, %rsi = A, %rdx = B,
#   %rcx = tmp, %r8 = x, %r9 = y
#
# GNU assembler, AT&T syntax (note the '%' register prefixes).

    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    # %rcx = (n & ~3) * 8  -> number of bytes covered by full 4-wide blocks
    mov     %rdi, %rcx
    and     $-4, %rcx
    shl     $3, %rcx

    mov     %rsi, %r11          # %r11 = current row of A (starts at A)
    xor     %r10d, %r10d        # i = 0

.row_loop:
    vxorpd  %ymm2, %ymm2, %ymm2    # vector accumulator for dotA
    vxorpd  %ymm3, %ymm3, %ymm3    # vector accumulator for dotB
    vxorpd  %xmm6, %xmm6, %xmm6    # scalar accumulator for dotA (tail)
    vxorpd  %xmm7, %xmm7, %xmm7    # scalar accumulator for dotB (tail)
    xor     %eax, %eax             # byte offset j*8 into the row / x

.vec_loop:
    cmp     %rcx, %rax
    jae     .tail
    vmovups (%r8,%rax), %ymm4        # x[j..j+3]
    vmovupd (%r11,%rax), %ymm5       # A[i][j..j+3]
    vfmadd231pd %ymm4, %ymm5, %ymm2  # accA += A_row * x
    vmovupd (%rdx,%rax), %ymm5       # B[i][j..j+3]
    vfmadd231pd %ymm4, %ymm5, %ymm3  # accB += B_row * x
    add     $32, %rax
    jmp     .vec_loop

.tail:
    # %rsi is free here (%r11 already holds the A row pointer)
    mov     %rdi, %rsi
    and     $3, %rsi
    je      .reduce
.tail_loop:
    vmovsd  (%r11,%rax), %xmm4        # A[i][j]
    vmulsd  (%r8,%rax), %xmm4, %xmm4  # * x[j]
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  (%rdx,%rax), %xmm5        # B[i][j]
    vmulsd  (%r8,%rax), %xmm5, %xmm5  # * x[j]
    vaddsd  %xmm5, %xmm7, %xmm7
    add     $8, %rax
    dec     %rsi
    jnz     .tail_loop

.reduce:
    # horizontal sum of vector dotA + scalar tail, times alpha
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4       # lane 0 = full vector sum
    vaddsd  %xmm6, %xmm4, %xmm4       # add scalar tail
    vmulsd  %xmm0, %xmm4, %xmm4       # alpha * dotA

    # horizontal sum of vector dotB + scalar tail, times beta
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5       # beta * dotB

    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)       # y[i]

    # advance row pointers for A and B by one row (n doubles each)
    lea     (%r11,%rdi,8), %r11
    lea     (%rdx,%rdi,8), %rdx
    inc     %r10
    cmp     %rdi, %r10
    jb      .row_loop

    ret
