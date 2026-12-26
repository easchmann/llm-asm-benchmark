/*
 * trmv: Multiply lower triangular matrix L by vector x, store result in y.
 * 
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * L is n x n row-major, only lower triangle (j <= i) is meaningful.
 * y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
 *
 * System V calling convention:
 *   %rdi = n
 *   %rsi = L
 *   %rdx = x
 *   %rcx = y
 */

    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = L
    movq    %rdx, %r14      # r14 = x
    movq    %rcx, %r15      # r15 = y

    # Check if n == 0 (shouldn't happen per spec, but be safe)
    cmpq    $0, %r12
    je      .Ldone

    # Set up loop variables
    # We'll iterate i from 0 to n-1
    # For each i, y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
    
    movq    $0, %rbx        # rbx = i (row index)

.Lloop_i:
    # Start y[i] = 0.0
    xorpd   %xmm0, %xmm0    # xmm0 = 0.0 (accumulator)
    xorpd   %xmm1, %xmm1    # xmm1 = 0.0 (accumulator, we'll use two accumulators for ILP)
    
    movq    $0, %r11        # r11 = j (column index)
    
.Lloop_j:
    # Compute index = i*n + j
    # L[i*n + j] is at r13 + 8*(i*n + j)
    # x[j] is at r14 + 8*j
    
    # We need L_val = *(L + (i*n + j)*8) and x_val = *(x + j*8)
    
    # Compute (i*n + j) * 8 for L
    # i*n + j
    movq    %r12, %rax      # rax = n
    imulq   %rbx, %rax      # rax = i * n
    addq    %r11, %rax      # rax = i*n + j
    leaq    (%r13, %rax, 8), %rax  # rax = &L[i*n + j]
    
    # Load L[i*n + j]
    movsd   (%rax), %xmm2   # xmm2 = L[i*n + j]
    
    # Load x[j]
    leaq    (%r14, %r11, 8), %rax  # rax = &x[j]
    movsd   (%rax), %xmm3   # xmm3 = x[j]
    
    # Accumulate: xmm0 += xmm2 * xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    
    # Increment j
    incq    %r11
    # Check if j <= i
    cmpq    %rbx, %r11
    jle     .Lloop_j
    
    # Store y[i] = xmm0
    leaq    (%r15, %rbx, 8), %rax  # rax = &y[i]
    movsd   %xmm0, (%rax)
    
    # Increment i
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lloop_i

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack, "", @progbits
