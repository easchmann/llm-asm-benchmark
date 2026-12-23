    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Arguments (System V x86-64):
    #   %rdi = n
    #   %rsi = pointer to input array a
    #   %rdx = pointer to output array out

    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12

    # Initialize running sum to 0
    xorl %ebx, %ebx

    # Use %r12 as loop counter i (starts at 0)
    xorl %r12d, %r12d

    # Check if n >= 4, if not jump to tail loop
    cmpq $4, %rdi
    jl  tail_loop

    # Main loop: process 4 elements at a time
    main_loop:
        # %r12 = current index i
        # %rsi = base of a
        # %rdx = base of out
        # %rbx = running sum

        # Compute base addresses
        leaq (%rsi, %r12, 8), %rax
        leaq (%rdx, %r12, 8), %rcx

        # Load 4 64-bit integers from a[i..i+3] into scalar registers
        # Using scalar loads to avoid YMM extraction complexity
        movq 0(%rax), %rax
        movq 8(%rax), %r13
        movq 16(%rax), %r14
        movq 24(%rax), %r15

        # Compute prefix sums:
        #   p0 = rbx + v0
        #   p1 = p0 + v1
        #   p2 = p1 + v2
        #   p3 = p2 + v3
        addq %rbx, %rax       # %rax = rbx + a[i]
        addq %rax, %r13       # %r13 = %rax + a[i+1]
        addq %r13, %r14       # %r14 = %r13 + a[i+2]
        addq %r14, %r15       # %r15 = %r14 + a[i+3]

        # Store the 4 results to out[i..i+3]
        movq %rax, 0(%rcx)
        movq %r13, 8(%rcx)
        movq %r14, 16(%rcx)
        movq %r15, 24(%rcx)

        # Update running sum
        movq %r15, %rbx

        # Increment index by 4
        addq $4, %r12

        # Check if we can process another 4-element chunk: i + 4 <= n
        # i.e., %r12 <= %rdi - 4
        leaq -4(%rdi), %rax
        cmpq %r12, %rax
        jle main_loop

        # Tail loop: process remaining elements one at a time
    tail_loop:
        cmpq %r12, %rdi
        jge done

        # Load a[i]
        movq (%rsi, %r12, 8), %rax

        # Update running sum
        addq %rax, %rbx

        # Store to out[i]
        movq %rbx, (%rdx, %r12, 8)

        # Increment index
        addq $1, %r12

        jmp tail_loop

    done:
    # Restore callee-saved registers
    popq %r12
    popq %rbx
    ret

    .size prefix_sum, .-prefix_sum
