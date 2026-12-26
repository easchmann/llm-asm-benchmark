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

    # Preserve alpha in a register (we'll use xmm0, but save to stack in case)
    # Actually, we'll keep alpha in xmm0 throughout by not using it for other purposes.
    # But we need to be careful. Let's save alpha to stack for safety.
    movsd   %xmm0, 40(%rbp)   # alpha at rbp+40

    # m -> r12, n -> r13, A -> r14, B -> r15
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # r10 = row stride of A (m * 8), r11 = row stride of B (n * 8)
    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r10              # r10 = m*8
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r11              # r11 = n*8

    # Outer loop over i = 0 .. m-1
    xorl    %eax, %eax              # i = 0

.L_outer:
    # i in %eax
    # j loop
    xorl    %ecx, %ecx              # j = 0

    # Precompute i * 8 for A column offset
    movl    %eax, %r8d
    shlq    $3, %r8                 # r8 = i * 8

    # Precompute i * (n*8) for B row i base
    movq    %rax, %r9
    mulq    %r11                    # r9 = i * (n*8) = i * n * 8

.L_jloop:
    # j in %ecx
    # sum = 0.0
    xorpd   %xmm1, %xmm1

    # k = i + 1
    movl    %eax, %edx
    addl    $1, %edx                # edx = i + 1

.L_kloop:
    # Load A[k*m + i]
    # offset = k * (m*8) + i*8
    # k is in %edx (32-bit), m*8 in %r10, i*8 in %r8
    movl    %edx, %r10d
    imulq   %r10, %r10             # r10 = k * m*8 ... wait, r10 was m*8. Need to save it.
    
    # Let me redo: save m*8 and n*8 to registers that aren't clobbered
    # Use r12 = m, r13 = n, and compute strides on fly or save to other regs.
    # Let's use r14 for A, r15 for B, r12 for m, r13 for n.
    # Strides: compute k * m * 8 using m in r12.
    
    # A[k*m + i] = A + (k*m + i) * 8
    # = A + (k * m + i) * 8
    # k is %edx, m is %r12
    movl    %edx, %r10d
    imulq   %r12, %r10             # r10 = k * m
    addq    %r8, %r10              # r10 = k*m + i  (r8 = i*8? No, r8 = i*8, but we need i not i*8)
    # Wait: A[k*m + i] index = k*m + i. Then offset = (k*m + i) * 8.
    # So: r10 = k * m + i, then r10 *= 8.
    # Let me redo:
    movl    %edx, %r10d
    imulq   %r12, %r10             # r10 = k * m
    # i is in %eax (lower 32 bits)
    addl    %eax, %r10d            # r10 = k * m + i
    imulq   $8, %r10               # r10 = (k*m + i) * 8
    movsd   (%r14, %r10), %xmm2    # xmm2 = A[k*m + i]

    # Load B[k*n + j]
    # index = k*n + j, offset = (k*n + j) * 8
    movl    %edx, %r11d
    imulq   %r13, %r11             # r11 = k * n
    addl    %ecx, %r11d            # r11 = k*n + j
    imulq   $8, %r11               # r11 = (k*n + j) * 8
    movsd   (%r15, %r11), %xmm3    # xmm3 = B[k*n + j]

    # xmm1 += xmm2 * xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    # k++
    addl    $1, %edx
    cmpl    %r12d, %edx            # compare k with m
    jl      .L_kloop

    # Now B[i*n + j] = alpha * (B[i*n + j] + sum)
    # offset = (i*n + j) * 8
    movl    %eax, %r10d
    imulq   %r13, %r10             # r10 = i * n
    addl    %ecx, %r10d            # r10 = i*n + j
    imulq   $8, %r10               # r10 = (i*n + j) * 8

    # Load B[i*n + j]
    movsd   (%r15, %r10), %xmm2    # xmm2 = B[i*n + j]

    # xmm2 = xmm2 + xmm1
    addsd   %xmm1, %xmm2

    # xmm2 *= alpha
    movsd   40(%rbp), %xmm3
    mulsd   %xmm3, %xmm2

    # Store back
    movsd   %xmm2, (%r15, %r10)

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
