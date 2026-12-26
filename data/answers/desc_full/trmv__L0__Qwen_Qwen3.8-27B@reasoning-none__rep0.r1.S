    .text
    .globl trmv
    .type trmv, @function

trmv:
    # System V ABI:
    #   %rdi = n
    #   %rsi = L
    #   %rdx = x
    #   %rcx = y

    # Save callee-saved registers: rbx, r12, r13, r14, r15
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Assign arguments to callee-saved regs
    movq    %rdi, %r12    # r12 = n
    movq    %rsi, %r13    # r13 = L base
    movq    %rdx, %r14    # r14 = x base
    movq    %rcx, %r15    # r15 = y base

    # Check if n <= 0
    cmpq    $0, %r12
    jle     .Ldone

    # Outer loop: i from 0 to n-1
    xorq    %rbx, %rbx    # i = 0

.Louter:
    # At entry: rbx = i
    # Compute row offset in bytes: i * n * 8
    movq    %r12, %r10
    imulq   %rbx, %r10    # r10 = i * n
    leaq    (%r13, %r10, 8), %r11  # r11 = L_base + i*n*8 (start of row i)

    # Accumulator for y[i]
    xorps   %xmm0, %xmm0  # y_i = 0.0

    # Inner loop: j from 0 to i
    xorq    %r8, %r8      # j = 0

.Linner:
    # L[i*n + j] is at r11 + j*8
    movsd   (%r11, %r8, 8), %xmm1  # xmm1 = L[i*n + j]

    # x[j] is at x_base + j*8
    movsd   (%r14, %r8, 8), %xmm2  # xmm2 = x[j]

    # y_i += L[i*n+j] * x[j]
    mulsd   %xmm2, %xmm1    # xmm1 = L[i*n+j] * x[j]
    addsd   %xmm1, %xmm0    # xmm0 += L[i*n+j] * x[j]

    incq    %r8             # j++
    cmpq    %rbx, %r8       # compare j with i
    jle     .Linner          # if j <= i, continue

    # Store y[i]
    movsd   %xmm0, (%r15, %rbx, 8)  # y[i] = accumulator

    incq    %rbx            # i++
    cmpq    %r12, %rbx      # compare i with n
    jl      .Louter         # if i < n, continue

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmv, .-trmv
