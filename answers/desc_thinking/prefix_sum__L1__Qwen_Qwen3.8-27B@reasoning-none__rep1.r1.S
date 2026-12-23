    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # System V calling convention:
    #   rdi = n
    #   rsi = a (const long *)
    #   rdx = out (long *)
    #
    # Compute prefix sum: out[i] = sum_{j=0..i} a[j]
    #
    # This is inherently sequential, so we use a simple scalar loop.

    # Save callee-saved registers
    pushq   %rbx

    movq    %rsi, %rax      # rax = a
    movq    %rdx, %rcx      # rcx = out
    movq    %rdi, %rdx      # rdx = n (loop counter)

    xorq    %rax, %rax      # This would be wrong, rax holds a
    # Let me redo this more carefully

    # Actually, let's use different registers
    # rdi = n
    # rsi = a
    # rdx = out
    # Use rbx for sum, r12 for index or use rdx as counter

    # Let's restart the register allocation:
    # rdi = n
    # rsi = a  
    # rdx = out
    # rbx = sum
    # r12 = current pointer to a (or use rsi directly)
    # r13 = current pointer to out (or use rdx directly)
    # r14 = n for comparison

    # I was clobbering registers. Let me do it cleanly:

    # Restore what we pushed
    popq    %rbx

    # Proper implementation:
    # rdi = n
    # rsi = a
    # rdx = out
    # Use rbx for running sum
    # Use r12 as pointer to current element in a
    # Use r13 as pointer to current element in out
    # Use r14 as loop counter

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r14      # r14 = n
    movq    %rsi, %r12      # r12 = a (pointer)
    movq    %rdx, %r13      # r13 = out (pointer)
    xorq    %rbx, %rbx      # rbx = 0 (running sum)

    # Loop: for i from 0 to n-1
.Lloop:
    testq   %r14, %r14
    jle     .Ldone

    # Load a[i]
    movq    (%r12), %rax    # rax = a[i]

    # s += a[i]
    addq    %rax, %rbx

    # out[i] = s
    movq    %rbx, (%r13)

    # Advance pointers
    addq    $8, %r12
    addq    $8, %r13

    # Decrement counter
    decq    %r14

    jmp     .Lloop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size prefix_sum, .-prefix_sum
