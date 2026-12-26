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
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Set up loop pointers
    # We'll iterate i from 0 to n-1
    # For each i, compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = L base
    movq    %rdx, %r14      # r14 = x base
    movq    %rcx, %r15      # r15 = y base

    # Check if n == 0 (though problem says n >= 1, handle gracefully)
    cmpq    $0, %r12
    je      .Ldone

    xorq    %r11, %r11      # r11 = i = 0

.Louter:
    # i is in %r11
    # Compute offset of row i in L: i * n * 8 bytes
    movq    %r12, %r10
    imulq   %r11, %r10
    shlq    $3, %r10
    addq    %r13, %r10      # r10 = &L[i][0]

    # Compute y[i] = sum_{j=0}^{i} L[i][j] * x[j]
    # Inner loop: j from 0 to i

    # Load initial value of y[i] (undefined, but we'll overwrite)
    # We'll accumulate the dot product

    xorps   %xmm7, %xmm7    # accumulator = 0
    movq    %r11, %r9       # r9 = j = 0

    cmpq    $0, %r11
    je      .Lstore_y       # if i == 0, y[0] = L[0][0]*x[0]

.Linner:
    # j is in %r9
    # Load L[i][j] from r10 + j*8
    # Load x[j] from r14 + j*8

    leaq    (%r10, %r9, 8), %r8
    movsd   (%r8), %xmm6

    leaq    (%r14, %r9, 8), %r8
    movsd   (%r8), %xmm5

    mulsd   %xmm5, %xmm6

    addsd   %xmm6, %xmm7

    incq    %r9
    cmpq    %r11, %r9
    jle     .Linner

.Lstore_y:
    # Store result to y[i]
    leaq    (%r15, %r11, 8), %r8
    movsd   %xmm7, (%r8)

    incq    %r11
    cmpq    %r12, %r11
    jl      .Louter

.Ldone:
    # Restore registers
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
