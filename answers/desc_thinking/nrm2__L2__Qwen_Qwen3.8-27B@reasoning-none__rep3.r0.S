# x86-64 Linux, System V calling convention
# double nrm2(long n, const double *x)
# Returns Euclidean norm: sqrt(sum of x[i]^2)
# Uses SSE2 for scalar operations, loop unrolling for performance.

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Arguments:
    #   %rdi = n
    #   %rsi = x pointer
    # Return in %xmm0

    # Save callee-saved registers we use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    movq %rsp, %rbp

    # %rdi = n, %rsi = x
    # We'll iterate over the array.
    # Use %xmm0 as accumulator for sum of squares.

    # Initialize accumulator to 0
    xorpd %xmm0, %xmm0

    # We will use a loop. For simplicity and correctness,
    # we do a simple loop without unrolling first,
    # but let's do a modest unrolling by 4 for performance.
    # Actually, let's keep it simple but correct: a basic loop.
    # The problem says n >= 1.

    # %rcx = n (counter)
    movq %rdi, %rcx
    # %rdi = x pointer (reuse)
    movq %rsi, %rdi

    # If n == 0, return 0. But n >= 1 per spec. Still handle gracefully.
    testq %rcx, %rcx
    je .Ldone

    # We'll do a loop processing 4 elements at a time when possible,
    # then handle the remainder.

    # First, handle the bulk of 4s
    # %rdi = x, %rcx = n

    # Align? We'll just do straightforward iteration.
    # Let's do: while (n >= 4) process 4, then process remaining.

    # For simplicity and to avoid complex alignment issues,
    # let's just do a simple loop one element at a time.
    # This is O(n) and correct.

    # Actually, let's do a reasonable unrolled version.
    # Process chunks of 4.

.Lloop4:
    cmpq $4, %rcx
    jl  .Ltail

    # Load 4 doubles
    movsd (%rdi),       %xmm1
    movsd 8(%rdi),      %xmm2
    movsd 16(%rdi),     %xmm3
    movsd 24(%rdi),     %xmm4

    # Square each
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    mulsd %xmm4, %xmm4

    # Add to accumulator
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0

    # Advance
    addq $32, %rdi
    subq $4, %rcx
    jmp  .Lloop4

.Ltail:
    # Process remaining 0-3 elements
    # %rcx is now 0, 1, 2, or 3

    testq %rcx, %rcx
    je  .Ldone

    # Process one at a time for the tail
.Ltail_loop:
    movsd (%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rdi
    decq %rcx
    jne .Ltail_loop

.Ldone:
    # Compute square root
    sqrtsd %xmm0, %xmm0

    # Restore
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp

    ret

    .size nrm2, .-nrm2
