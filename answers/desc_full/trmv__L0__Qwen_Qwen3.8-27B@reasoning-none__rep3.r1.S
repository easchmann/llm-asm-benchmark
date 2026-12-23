# trmv: y = L * x where L is lower-triangular (row-major), x is input vector, y is output
# System V AMD64 ABI:
#   %rdi = n
#   %rsi = L (const double *)
#   %rdx = x (const double *)
#   %rcx = y (double *)

    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # %rdi = n
    # %rsi = L
    # %rdx = x
    # %rcx = y

    # Save n, L, x, y in registers we won't clobber
    movq    %rdi, %r12     # n
    movq    %rsi, %r13     # L
    movq    %rdx, %r14     # x
    movq    %rcx, %r15     # y

    # If n == 0, just return (though spec says n >= 1, be safe)
    testq   %r12, %r12
    jle     .Ldone

    # We'll iterate i from 0 to n-1
    # For each i, compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]

    # Use scalar loop for simplicity and correctness with variable n
    # i = 0
    xorl    %eax, %eax     # i

.Louter:
    # Start: y[i] = 0.0
    # i is in %eax
    # row_ptr = L + i * n
    # Let's compute the base pointer for row i

    # %rax = i (already)
    # We need to be careful with 64-bit indices
    movq    %rax, %rbx     # rbx = i

    # row_start = L + i * n
    # %r12 = n, %rbx = i
    # Compute i * n
    movq    %r12, %r11
    imulq   %r12, %r11     # r11 = i * n
    leaq    (%r13, %r11, 8), %r11  # r11 = &L[i*n] (row start)

    # Now iterate j from 0 to i
    # For each j, add L[row_start + j] * x[j]
    # 
    # We'll use a simple scalar loop
    # acc = 0.0
    xorps   %xmm0, %xmm0   # acc = 0.0

    # j = 0
    xorl    %ecx, %ecx     # j in ecx

.Linner:
    # Load L[row_start + j]
    # row_start is %r11, j is %ecx
    # offset = j * 8
    movl    %ecx, %r8d
    salq    $3, %r8         # r8 = j * 8
    movsd   (%r11, %r8), %xmm1

    # Load x[j]
    movl    %ecx, %r9d
    salq    $3, %r9         # r9 = j * 8
    movsd   (%r14, %r9), %xmm2

    # Multiply and add
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # j++
    incl    %ecx

    # Check if j <= i
    # i is in %ebx
    cmpl    %ebx, %ecx
    jle     .Linner

    # Store y[i] = acc
    # y[i] is at y + i*8
    movl    %eax, %r10d
    salq    $3, %r10        # r10 = i * 8
    movsd   %xmm0, (%r15, %r10)

    # i++
    incl    %eax

    # Check if i < n
    cmpl    %r12d, %eax
    jl      .Louter

.Ldone:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
