    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V AMD64 ABI:
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp

atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # Save argument registers
    pushq   %r9
    pushq   %r8
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %rdi

    # Reload arguments from stack
    # 0(%rsp)  = m
    # 8(%rsp)  = n
    # 16(%rsp) = A
    # 24(%rsp) = x
    # 32(%rsp) = y
    # 40(%rsp) = tmp

    movq    0(%rsp), %rdi       # m
    movq    8(%rsp), %rsi       # n
    movq    16(%rsp), %rdx      # A
    movq    24(%rsp), %rcx      # x
    movq    32(%rsp), %r8       # y
    movq    40(%rsp), %r9       # tmp

    # Zero out y[0..n-1]
    xorq    %r10, %r10          # j = 0
    cmpq    $0, %rsi
    jle     .Lzero_done
.Lzero_loop:
    # Use movsd with a constant zero: create zero in xmm0
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r8, %r10, 8)
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Lzero_loop
.Lzero_done:

    # Main loop: for i = 0 to m-1
    xorq    %r10, %r10          # i = 0
    cmpq    $0, %rdi
    jle     .Lall_done
.Lrow_loop:
    # i = r10
    # Compute dot = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # row_base = A + i*n
    imulq   %rsi, %r10, %r12    # r12 = i * n

    # Dot product
    pxor    %xmm0, %xmm0        # accumulator
    xorq    %r13, %r13          # j = 0
    cmpq    $0, %rsi
    jle     .Ldot_done
.Ldot_loop:
    # A[i*n+j] at rdx + (r12+r13)*8
    # x[j] at rcx + r13*8
    leaq    0(%r12, %r13, 1), %r15  # r15 = r12 + r13
    movsd   0(%rdx, %r15, 8), %xmm1
    movsd   0(%rcx, %r13, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r13
    cmpq    %rsi, %r13
    jl      .Ldot_loop
.Ldot_done:

    # Store dot in tmp[i]
    # tmp[i] at r9 + r10*8
    movsd   %xmm0, 0(%r9, %r10, 8)

    # Update y: for j = 0 to n-1: y[j] += A[i*n+j] * dot
    # dot is in xmm0 (low 64 bits)
    xorq    %r13, %r13          # j = 0
    cmpq    $0, %rsi
    jle     .Lupdate_done
.Lupdate_loop:
    # A[i*n+j] at (rdx + (r12+r13)*8)
    leaq    0(%r12, %r13, 1), %r15  # r15 = r12 + r13
    movsd   0(%rdx, %r15, 8), %xmm1
    # Multiply by dot
    mulsd   %xmm0, %xmm1
    # y[j] += xmm1
    addsd   0(%r8, %r13, 8), %xmm1
    movsd   %xmm1, 0(%r8, %r13, 8)
    incq    %r13
    cmpq    %rsi, %r13
    jl      .Lupdate_loop
.Lupdate_done:

    # Next row
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop
.Lall_done:

    # Epilogue
    addq    $64, %rsp           # pop 8 qwords
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
