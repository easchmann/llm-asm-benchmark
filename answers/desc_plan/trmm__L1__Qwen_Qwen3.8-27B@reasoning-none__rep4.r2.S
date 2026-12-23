# trmm: in-place lower-triangular solve
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# System V x86-64 calling convention:
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B
#
# Memory layout:
#   A is m x m row-major
#   B is m x n row-major
#   A is unit lower triangular: A[k][i] for k > i are used
#   B is overwritten in place
#
# Computation:
#   for i = 0 to m-1:
#     for j = 0 to n-1:
#       sum = 0
#       for k = i+1 to m-1:
#         sum += A[k*m + i] * B[k*n + j]
#       B[i*n + j] = alpha * (B[i*n + j] + sum)

    .globl trmm
    .type  trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Preserve alpha in xmm0 (we'll keep it there and not clobber it)
    # m -> r12, n -> r13, A -> r14, B -> r15
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # Outer loop over i = 0 .. m-1
    xorl    %eax, %eax              # i = 0

.L_outer:
    # i in %eax
    # j loop
    xorl    %ecx, %ecx              # j = 0

.L_jloop:
    # j in %ecx
    # sum = 0.0
    xorpd   %xmm1, %xmm1

    # k = i + 1
    movl    %eax, %edx
    addl    $1, %edx                # edx = i + 1

    # If i+1 >= m, skip k-loop (sum remains 0)
    cmpl    %r12d, %edx
    jge     .L_kdone

.L_kloop:
    # Load A[k*m + i]
    # offset = (k*m + i) * 8
    movl    %edx, %r10d
    imulq   %r12, %r10             # r10 = k * m
    addl    %eax, %r10d            # r10 = k * m + i
    leaq    (%r14, %r10, 8), %r11  # r11 = &A[k*m + i]
    movsd   (%r11), %xmm2          # xmm2 = A[k*m + i]

    # Load B[k*n + j]
    # offset = (k*n + j) * 8
    movl    %edx, %r11d
    imulq   %r13, %r11             # r11 = k * n
    addl    %ecx, %r11d            # r11 = k*n + j
    leaq    (%r15, %r11, 8), %r11  # r11 = &B[k*n + j]
    movsd   (%r11), %xmm3          # xmm3 = B[k*n + j]

    # xmm1 += xmm2 * xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    # k++
    addl    $1, %edx
    cmpl    %r12d, %edx
    jl      .L_kloop

.L_kdone:
    # Now B[i*n + j] = alpha * (B[i*n + j] + sum)
    # offset = (i*n + j) * 8
    movl    %eax, %r10d
    imulq   %r13, %r10             # r10 = i * n
    addl    %ecx, %r10d            # r10 = i*n + j
    leaq    (%r15, %r10, 8), %r10  # r10 = &B[i*n + j]

    # Load B[i*n + j]
    movsd   (%r10), %xmm2          # xmm2 = B[i*n + j]

    # xmm2 = xmm2 + xmm1
    addsd   %xmm1, %xmm2

    # xmm2 *= alpha (alpha is in xmm0)
    mulsd   %xmm0, %xmm2

    # Store back
    movsd   %xmm2, (%r10)

    # j++
    addl    $1, %ecx
    cmpl    %r13d, %ecx
    jl      .L_jloop

    # i++
    addl    $1, %eax
    cmpl    %r12d, %eax
    jl      .L_outer

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
