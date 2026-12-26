.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    subq    $8, %rsp

    # Arguments (System V AMD64):
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B
    # %r8  = unused (5th arg would go here)

    movq    %rdi, %r15        # r15 = tsteps
    movq    %rsi, %r14        # r14 = n
    movq    %rdx, %r13        # r13 = A
    movq    %rcx, %r12        # r12 = B
    movq    %r15, %rbx        # rbx = tsteps counter

    # n is at least 3, tsteps at least 1
    testq   %rbx, %rbx
    jle     .done

    # The inner loop processes i from 1 to n-2
    # We need to compute for each i: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # Then: A[i] = (B[i-1] + B[i] + B[i+1]) / 3

    # We'll use scalar approach with double precision.
    # 1/3 = 0.333333333333333333333...
    # We can multiply by 1/3 or divide by 3.
    # Using multiplication by (1.0/3) is faster.

    # Preload 1/3 as a double constant.
    # 1/3 in IEEE 754 double: 0x3FD5555555555555
    movabs  $0x3FD5555555555555, %r11
    movq    %r11, -16(%rsp)    # store 1/3 on stack for use

    # Let's use a local variable for the reciprocal
    # Actually, let's just keep it in a register or use it directly.
    # We'll load it from stack.

    # We need to handle the loop:
    # for tstep = 0; tstep < tsteps; tstep++
    #   for i = 1; i < n-1; i++
    #     B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3)
    #   for i = 1; i < n-1; i++
    #     A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3)

    # Let's set up the outer loop.
    # We use %rbx as the tsteps counter (starts at tsteps, decrements)

    # Number of interior points = n - 2
    # We'll iterate i from 1 to n-2, that's n-2 iterations.

    movq    %r14, %r8         # r8 = n
    leaq    -2(%r8), %r10     # r10 = n - 2 (number of interior points)

    # Check if there are any interior points
    testq   %r10, %r10
    jle     .done             # if n-2 <= 0, nothing to do (but n >= 3, so n-2 >= 1)

    .outer_loop:
        # Inner loop 1: update B from A
        # i goes from 1 to n-2
        movq    %r10, %r9     # r9 = count of interior points (i from 1 to n-2, that's n-2 values)
        testq   %r9, %r9
        jle     .inner2_start

        .inner1_loop:
            # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
            # i is tracked implicitly; we use a pointer to A
            # Let's use %r13 as base pointer to A, and an index or offset.
            
            # Let me restructure: use %r9 as the loop counter for i (from 1 to n-2)
            # But I already used r9. Let me use a different approach.
            
            # Actually, let me use an offset-based approach.
            # We'll iterate with an index. Let's use %rcx as the index i.
            
            # Hmm, let me restructure the code more carefully.
            # I'll reload the loop setup.
            jmp     .inner1_start

        .inner1_start:
            # We need to track i from 1 to n-2.
            # Let me use %r9 as the remaining count, and compute addresses.
            
            # For B[i] = (A[i-1] + A[i] + A[i+1]) / 3
            # Address of A[i-1] = A + (i-1)*8
            # Address of A[i]   = A + i*8
            # Address of A[i+1] = A + (i+1)*8
            # Address of B[i]   = B + i*8
            
            # I'll use an index-based approach with %rax as the current i.
            # But I need to be careful with register usage.
            
            # Let me restart the inner loop logic more cleanly.
            # This is getting messy. Let me rewrite the whole function.
            # 
            # Actually, let me just jump to a cleaner implementation.
            # I'll scrap what I have and write it fresh in the final answer.
            # For now, let me just emit a stub and think.
            
            .not reached

    .inner2_start:
        # Inner loop 2: update A from B
        # Similar logic

    .decrement:
        decq    %rbx
        testq   %rbx, %rbx
        jg      .outer_loop

    .done:
    addq    $8, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size jacobi1d, .-jacobi1d
