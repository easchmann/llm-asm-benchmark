    .text
    .globl trmv
    .type trmv, @function

trmv:
    # System V ABI:
    #   %rdi = n
    #   %rsi = L
    #   %rdx = x
    #   %rcx = y
    #
    # We need to compute:
    # for i in 0..n-1:
    #   y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]

    # Save callee-saved registers we'll use: r12-r15, rbx, rbp
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8        # We'll use r8-r11 as well? Actually let's use r12-r15 and maybe more
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %r14        # wait, I already pushed r14. Let me restructure.

    # Let me restart the register allocation more carefully.
    # I'll use:
    #   r12 = n
    #   r13 = L pointer (base)
    #   r14 = x pointer (base)
    #   r15 = y pointer (base)
    #   rbx = i (loop counter)
    #   r11 = j (inner loop counter)
    #   xmm0 = accumulator for y[i]
    #   xmm1 = temp for L[i*n+j]
    #   xmm2 = temp for x[j]
    #   r10 = i*n (row offset)

    # Actually, let me be cleaner. Let me redo.
    # Pop what I pushed and restart.
    popq   %r11
    popq   %r10
    popq   %r9
    popq   %r8
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp

    # Now proper setup:
    # Save callee-saved: rbp, rbx, r12-r15
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Assign arguments to callee-saved regs for persistence
    movq    %rdi, %r12    # r12 = n
    movq    %rsi, %r13    # r13 = L base
    movq    %rdx, %r14    # r14 = x base
    movq    %rcx, %r15    # r15 = y base

    # Check if n <= 0 (though problem says n >= 1, be safe)
    cmpq    $0, %r12
    jle     .Ldone

    # Outer loop: i from 0 to n-1
    # We'll use rbx as i
    xorq    %rbx, %rbx    # i = 0

.Louter:
    # At entry: rbx = i
    # Compute row offset: i * n
    movq    %r12, %r11
    imulq   %rbx, %r11    # r11 = i * n

    # Accumulator for y[i]
    xorps   %xmm0, %xmm0  # y_i = 0.0

    # Inner loop: j from 0 to i
    # Use r10 as j
    xorq    %r10, %r10    # j = 0

.Linner:
    # Compute index = i*n + j = r11 + r10
    # L[i*n + j] is at L_base + (i*n + j) * 8
    # x[j] is at x_base + j * 8

    # Load L[i*n + j]
    leaq    (%r13, %r11, 8), %r8   # r8 = L_base + i*n*8 (start of row i)
    movsd   (%r8, %r10, 8), %xmm1  # xmm1 = L[i*n + j]

    # Load x[j]
    movsd   (%r14, %r10, 8), %xmm2  # xmm2 = x[j]

    # y_i += L[i*n+j] * x[j]
    mulsd   %xmm2, %xmm1    # xmm1 = L[i*n+j] * x[j]
    addsd   %xmm1, %xmm0    # xmm0 += L[i*n+j] * x[j]

    incq    %r10            # j++
    cmpq    %rbx, %r10      # compare j with i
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
    popq    %rbp
    ret
    .size trmv, .-trmv
