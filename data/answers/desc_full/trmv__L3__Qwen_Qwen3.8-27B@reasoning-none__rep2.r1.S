# trmv: multiply lower triangular matrix L by vector x, store in y
# void trmv(long n, const double *L, const double *x, double *y)
#
# System V calling convention:
#   %rdi = n
#   %rsi = L
#   %rdx = x
#   %rcx = y
#
# L is n x n row-major, only lower triangle (j <= i) is valid.
# y[i] = sum_{j=0}^{i} L[i][j] * x[j]

    .text
    .globl trmv
    .type trmv, @function

trmv:
    # n is in %rdi
    # L is in %rsi
    # x is in %rdx
    # y is in %rcx

    # Save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Set up loop pointers
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = L base
    movq    %rdx, %r14      # r14 = x base
    movq    %rcx, %r15      # r15 = y base

    # Check if n == 0 (though problem says n >= 1, handle gracefully)
    cmpq    $0, %r12
    je      .Ldone

    # r11 = i = 0
    xorq    %r11, %r11

.Louter:
    # i is in %r11
    # Compute offset of row i in L: i * n * 8 bytes
    # Row pointer: &L[i][0]
    leaq    (%r13, %r11, 8), %rax   # This is wrong, we need i*n*8
    # Actually, let me compute it properly
    movq    %r12, %rax
    imulq   %r11, %rax
    shlq    $3, %rax
    addq    %r13, %rax              # rax = &L[i][0]

    # Compute y[i] = sum_{j=0}^{i} L[i][j] * x[j]
    # Inner loop: j from 0 to i
    # Accumulator for dot product
    xorpd   %xmm0, %xmm0            # accumulator = 0

    # If i == 0, we only have one term
    testq   %r11, %r11
    je      .Lstore_y_i

    # j goes from 0 to i
    movq    $0, %r8                 # r8 = j

.Linner:
    # j is in %r8
    # Load L[i][j] from rax + j*8
    leaq    (%rax, %r8, 8), %rcx
    movsd   (%rcx), %xmm1

    # Load x[j] from r14 + j*8
    leaq    (%r14, %r8, 8), %rcx
    movsd   (%rcx), %xmm2

    mulsd   %xmm2, %xmm1

    addsd   %xmm1, %xmm0

    incq    %r8
    cmpq    %r11, %r8
    jle     .Linner

.Lstore_y_i:
    # Store result to y[i]
    leaq    (%r15, %r11, 8), %rcx
    movsd   %xmm0, (%rcx)

    incq    %r11
    cmpq    %r12, %r11
    jl      .Louter

.Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
