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
    pushq %r14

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

        # Extract the 4 values to scalar registers
        # For YMM, vpextrq requires: vpextrq $imm, %ymm, %r64
        # But gas may need explicit form. Use vextracti128 + vpextrq for XMM parts.
        # Alternative: use vmovq with offsets? Not for YMM.
        # Use vpextrq with the correct syntax: vpextrq $imm, %ymm, %reg
        # The issue before was operand size mismatch. Let's use the form:
        #   vpextrq $0, %ymm0, %rax
        # This should work in AT&T syntax with GAS if AVX2 is available.
        # If GAS complains, we can use:
        #   vextracti128 $0, %ymm0, %xmm0
        #   vextracti128 $1, %ymm0, %xmm1
        #   vmovq %xmm0, %rax
        #   vpextrq $1, %xmm0, %rcx
        #   vmovq %xmm1, %r13
        #   vpextrq $1, %xmm1, %r14
        # This is more verbose but guaranteed to work.

        # Let's use the vextracti128 approach to be safe.
        vextracti128 $0, %ymm0, %xmm0
        vextracti128 $1, %ymm0, %xmm1

        vmovq %xmm0, %rax
        vmovq %xmm1, %r13
        vpextrq $1, %xmm0, %rcx
        vpextrq $1, %xmm1, %r14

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
        # Use lea and cmp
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
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size prefix_sum, .-prefix_sum
