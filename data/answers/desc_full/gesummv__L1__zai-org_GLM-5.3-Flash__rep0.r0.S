# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A
#   rdx  = B
#   rcx  = tmp
#   r8   = x
#   r9   = y
#
# For each row i (0-based):
#   tmp[i] = sum_j A[i*n+j] * x[j]
#   y[i]   = sum_j B[i*n+j] * x[j]
#   y[i]   = alpha*tmp[i] + beta*(sumB)
#
# Uses only AVX (128-bit) scalar-double instructions.

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    # r10 : outer loop counter (rows remaining)
    # r11 : inner loop counter (column index j)
    # rdi : n (kept intact for row-stride and inner bound)
    # rsi : current row pointer into A
    # rdx : current row pointer into B
    # rcx : current pointer into tmp (written forward)
    # r9  : current pointer into y  (written forward)
    # xmm0: alpha, xmm1: beta
    # xmm5: running sum for A-row * x
    # xmm6: running sum for B-row * x
    # xmm2: scratch

    movq    %rdi, %r10              # i counter = n

.Louter_loop:
    xorl    %r11d, %r11d            # j = 0
    vxorpd  %xmm5, %xmm5, %xmm5     # sumA = 0.0
    vxorpd  %xmm6, %xmm6, %xmm6     # sumB = 0.0

.Linner_loop:
    # sumA += A[i][j] * x[j]
    vmovsd  (%rsi,%r11,8), %xmm2
    vmulsd  (%r8,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5

    # sumB += B[i][j] * x[j]
    vmovsd  (%rdx,%r11,8), %xmm2
    vmulsd  (%r8,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6

    incq    %r11
    cmpq    %rdi, %r11
    jb      .Linner_loop

    # tmp[i] = sumA
    vmovsd  %xmm5, (%rcx)
    addq    $8, %rcx

    # y[i] = alpha * sumA + beta * sumB
    vmulsd  %xmm5, %xmm0, %xmm5     # xmm5 = alpha * tmp[i]
    vmulsd  %xmm6, %xmm1, %xmm6     # xmm6 = beta  * sumB
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r9)
    addq    $8, %r9

    # advance row pointers by n doubles (one row)
    leaq    (%rsi,%rdi,8), %rsi
    leaq    (%rdx,%rdi,8), %rdx

    decq    %r10
    jne     .Louter_loop

    vzeroupper
    ret

    .size gesummv, .-gesummv
