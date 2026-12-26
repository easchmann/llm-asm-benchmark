    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    # Save callee-saved registers we will use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Set up pointers
    # r12 = a (input pointer)
    # r13 = out (output pointer)
    # r14 = n
    # r15 = 0 (running sum)
    movq %rsi, %r12
    movq %rdx, %r13
    movq %rdi, %r14
    xorq %r15, %r15

    # If n is small, just do a simple loop
    # We'll unroll by 4 for efficiency
    # Let's handle in chunks of 4

    # Main loop: process 4 elements at a time if possible
.Lloop_check:
    cmpq $4, %r14
    jl .Lscalar

.Lvec_loop:
    # Load 4 longs from input
    movq (%r12), %rax
    movq 8(%r12), %rcx
    movq 16(%r12), %rdx
    movq 24(%r12), %r8

    # Compute cumulative sums
    addq %rax, %r15
    movq %r15, (%r13)

    addq %rcx, %r15
    movq %r15, 8(%r13)

    addq %rdx, %r15
    movq %r15, 16(%r13)

    addq %r8, %r15
    movq %r15, 24(%r13)

    # Advance pointers and counter
    addq $32, %r12
    addq $32, %r13
    subq $4, %r14

    cmpq $4, %r14
    jge .Lvec_loop

    # Handle remaining elements (0 to 3)
    # Check if there are more
    testq %r14, %r14
    jz .Ldone_scalar

    # Remaining: 1, 2, or 3 elements
    # We can just fall through to scalar handling from here

.Lscalar:
    testq %r14, %r14
    jz .Ldone_scalar

.Lscalar_loop:
    movq (%r12), %rax
    addq %rax, %r15
    movq %r15, (%r13)

    addq $8, %r12
    addq $8, %r13
    decq %r14

    testq %r14, %r14
    jnz .Lscalar_loop

.Ldone_scalar:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size prefix_sum, .-prefix_sum
