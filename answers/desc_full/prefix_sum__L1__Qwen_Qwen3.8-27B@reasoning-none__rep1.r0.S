    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Arguments:
    #   rdi = n
    #   rsi = a
    #   rdx = out
    #
    # We compute prefix sum:
    #   s = 0
    #   for i in 0..n-1:
    #       s += a[i]
    #       out[i] = s

    # Save callee-saved registers we might use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to convenient registers
    movq    %rdi, %r14       # n
    movq    %rsi, %r12       # a
    movq    %rdx, %r13       # out

    # If n is small, just do a simple loop
    # Let's use a simple loop for correctness first.
    # We can optimize later if needed, but let's start simple.

    # Set up loop
    movq    $0, %rbx         # i = 0
    movq    $0, %r15         # s = 0

.Lloop:
    # Check if i >= n
    cmpq    %r14, %rbx
    jge     .Ldone

    # Load a[i]
    movq    (%r12, %rbx, 8), %rax
    # s += a[i]
    addq    %rax, %r15
    # out[i] = s
    movq    %r15, (%r13, %rbx, 8)

    # i++
    incq    %rbx
    jmp     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size prefix_sum, .-prefix_sum
