    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # System V AMD64 ABI:
    #   %rdi = n
    #   %rsi = a
    #   %rdx = out

    # Save caller-saved registers we need, and set up our working registers
    # We need to preserve: rbx, rsp, rbp, r12, r13, r14, r15
    # We'll use r12, r13, r14, r15 for our work since they're callee-saved
    # Actually, let's save what we need and use them.

    # Save callee-saved registers we plan to use
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Set up:
    # r12 = n
    # r13 = a pointer
    # r14 = out pointer
    # r15 = running sum
    # rbx = loop counter (i)

    mov    %rdi, %r12       # r12 = n
    mov    %rsi, %r13       # r13 = a
    mov    %rdx, %r14       # r14 = out
    xor    %r15, %r15       # r15 = running sum = 0
    xor    %rbx, %rbx       # rbx = 0 (loop index)

    test   %r12, %r12
    jle    .Lprefix_done

.Lprefix_loop:
    # Load a[i]
    mov    (%r13,%rbx,8), %rax   # rax = a[i]

    # running sum += a[i]
    add    %rax, %r15

    # out[i] = running sum
    mov    %r15, (%r14,%rbx,8)

    # i++
    inc    %rbx

    # Check if done
    cmp    %rbx, %r12
    jl     .Lprefix_loop

.Lprefix_done:
    # Restore callee-saved registers
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx

    ret

    .size prefix_sum, .-prefix_sum
