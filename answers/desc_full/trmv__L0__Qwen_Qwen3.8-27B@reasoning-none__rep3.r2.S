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
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi = n
    # %rsi = L
    # %rdx = x
    # %rcx = y

    # Save in callee-saved registers
    movq    %rdi, %r12     # n
    movq    %rsi, %r13     # L
    movq    %rdx, %r14     # x
    movq    %rcx, %r15     # y

    # If n == 0, just return (though spec says n >= 1, be safe)
    testq   %r12, %r12
    jle     .Ldone

    # i is the outer loop counter
    xorl    %ebx, %ebx     # i = 0, %ebx holds i (32-bit is enough since we compare with n)

.Louter:
    # %ebx = i
    # Compute row_start = L + i * n
    # i * n in 64-bit
    movq    %rbx, %r11
    imulq   %r12, %r11     # r11 = i * n
    leaq    (%r13, %r11, 8), %r11  # r11 = &L[i*n] (row start)

    # Inner loop: j from 0 to i
    # acc = 0.0
    xorps   %xmm0, %xmm0   # acc = 0.0

    # j = 0
    xorl    %eax, %eax     # j in %eax

.Linner:
    # Load L[row_start + j]
    # offset = j * 8
    movq    %rax, %r8
    salq    $3, %r8        # r8 = j * 8
    movsd   (%r11, %r8), %xmm1

    # Load x[j]
    movq    %rax, %r9
    salq    $3, %r9        # r9 = j * 8
    movsd   (%r14, %r9), %xmm2

    # Multiply and add: acc += L[row_start + j] * x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # j++
    incl    %eax

    # Check if j <= i
    cmpl    %ebx, %eax
    jle     .Linner

    # Store y[i] = acc
    # y[i] is at y + i*8
    movq    %rbx, %r10
    salq    $3, %r10       # r10 = i * 8
    movsd   %xmm0, (%r15, %r10)

    # i++
    incl    %ebx

    # Check if i < n
    # n is in %r12 (64-bit)
    cmpl    %r12d, %ebx
    jl      .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
