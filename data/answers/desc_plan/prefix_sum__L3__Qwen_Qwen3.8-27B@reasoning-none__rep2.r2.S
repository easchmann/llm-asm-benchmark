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
    pushq %r13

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

        # Load 4 64-bit integers from a[i..i+3] into ymm0
        vmovdqu (%rsi, %r12, 8), %ymm0

        # Extract the 4 values
        # vpextrq with YMM source needs the register operand form
        vpextrq $0, %ymm0, %rax
        vpextrq $1, %ymm0, %rcx
        vpextrq $2, %ymm0, %r13
        vpextrq $3, %ymm0, %r14

        # Compute prefix sums
        addq %rbx, %rax
        addq %rax, %rcx
        addq %rcx, %r13
        addq %r13, %r14

        # Store the 4 results to out[i..i+3]
        movq %rax, (%rdx, %r12, 8)
        movq %rcx, 8(%rdx, %r12, 8)
        movq %r13, 16(%rdx, %r12, 8)
        movq %r14, 24(%rdx, %r12, 8)

        # Update running sum
        movq %r14, %rbx

        # Increment index by 4
        addq $4, %r12

        # Check if we can process another 4-element chunk: i + 4 <= n
        # i.e., %r12 <= %rdi - 4
        movq %rdi, %rax
        subq $4, %rax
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
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size prefix_sum, .-prefix_sum
