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

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Proper register allocation:
    # rdi = n (input)
    # rsi = a (input)
    # rdx = out (input)
    # Use rbx for running sum
    # Use r12 as pointer to current element in a
    # Use r13 as pointer to current element in out
    # Use r14 as loop counter (remaining iterations)

    movq    %rsi, %r12      # r12 = a (pointer to current element)
    movq    %rdx, %r13      # r13 = out (pointer to current element)
    movq    %rdi, %r14      # r14 = n (loop counter)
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
