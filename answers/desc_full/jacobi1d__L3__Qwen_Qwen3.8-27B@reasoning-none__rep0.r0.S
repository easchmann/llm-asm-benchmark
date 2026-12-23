# jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B
#
# Computes tsteps iterations of:
#   for i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#   for i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
#
# Only interior elements (indices 1..n-2) are modified.

    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .p2align 4

jacobi1d:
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
    movq    %rdi, %r12   # r12 = tsteps
    movq    %rsi, %r13   # r13 = n
    movq    %rdx, %r14   # r14 = A
    movq    %rcx, %r15   # r15 = B

    # Number of interior elements: n - 2
    leaq    -2(%r13), %r11   # r11 = n - 2 (number of interior elements)

    # If no interior elements, just return
    testq   %r11, %r11
    jle     .Ldone

    # Load divisor 3.0
    movsd   .Lthree(%rip), %xmm0
    # We need 1/3.0 for scaling: sum / 3.0
    # Actually, let's compute sum and then multiply by 1/3.0
    # Or: (a+b+c)/3.0 = a*inv3 + b*inv3 + c*inv3
    # Let's use: divide by 3.0 or multiply by 1/3.0
    # I'll use division for clarity, but multiplication by 1/3.0 is faster.
    # Let's precompute 1.0/3.0
    movsd   .Linvthree(%rip), %xmm1   # xmm1 = 1/3.0

    # Main loop over tsteps
    testq   %r12, %r12
    jle     .Ldone

.Ltstep_loop:
    # === First half: compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1..n-2 ===
    # i goes from 1 to n-2 (inclusive)
    # A base = r14, B base = r15
    # For interior index i, A[i-1] is at A + (i-1)*8, A[i] at A + i*8, A[i+1] at A + (i+1)*8
    # B[i] is at B + i*8

    movq    $1, %r10          # r10 = i (current index)
    cmpq    %r11, %r10        # r10 >= r11 (n-2)?
    jge     .Lb_done

.Lb_inner:
    # Load A[i-1], A[i], A[i+1]
    movq    %r14, %rax
    leaq    -8(%rax, %r10, 8), %rax   # A + (i-1)*8
    movsd   (%rax), %xmm2
    leaq    0(%r14, %r10, 8), %rax    # A + i*8
    movsd   (%rax), %xmm3
    leaq    8(%r14, %r10, 8), %rax    # A + (i+1)*8
    movsd   (%rax), %xmm4

    # sum = A[i-1] + A[i]
    addsd   %xmm3, %xmm2
    # sum += A[i+1]
    addsd   %xmm4, %xmm2
    # result = sum * (1/3.0)
    mulsd   %xmm1, %xmm2

    # Store to B[i]
    leaq    0(%r15, %r10, 8), %rax    # B + i*8
    movsd   %xmm2, (%rax)

    incq    %r10
    cmpq    %r11, %r10
    jl      .Lb_inner

.Lb_done:
    # === Second half: compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1..n-2 ===
    movq    $1, %r10
    cmpq    %r11, %r10
    jge     .La_done

.La_inner:
    # Load B[i-1], B[i], B[i+1]
    movq    %r15, %rax
    leaq    -8(%rax, %r10, 8), %rax   # B + (i-1)*8
    movsd   (%rax), %xmm2
    leaq    0(%r15, %r10, 8), %rax    # B + i*8
    movsd   (%rax), %xmm3
    leaq    8(%r15, %r10, 8), %rax    # B + (i+1)*8
    movsd   (%rax), %xmm4

    # sum = B[i-1] + B[i]
    addsd   %xmm3, %xmm2
    # sum += B[i+1]
    addsd   %xmm4, %xmm2
    # result = sum * (1/3.0)
    mulsd   %xmm1, %xmm2

    # Store to A[i]
    leaq    0(%r14, %r10, 8), %rax    # A + i*8
    movsd   %xmm2, (%rax)

    incq    %r10
    cmpq    %r11, %r10
    jl      .La_inner

.La_done:
    decq    %r12
    testq   %r12, %r12
    jg      .Ltstep_loop

.Ldone:
    # Restore callee-saved registers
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

    .section .rodata
    .align 8
    .Lthree:
    .long   0x0
    .long   0x40080000      # 3.0
    .Linvthree:
    .long   0
    .long   0x3FD55556      # 1/3.0 ≈ 0.33333333333333331482961625624739...
