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
    # We can parallelize this with a tree-based approach, but given that
    # we need the full prefix sum (not just the total), let's think about
    # what parallelism is possible.
    #
    # A simple approach: iterate through the array, accumulating a running sum
    # and storing it. We can process multiple elements at a time using SIMD
    # to read them, but the prefix sum is inherently sequential in the sense
    # that each output depends on the previous output.
    #
    # However, we can use a divide-and-conquer or tree approach:
    # 1. Compute partial sums for chunks
    # 2. Combine them
    #
    # But for simplicity and correctness, let's consider a hybrid:
    # - For small n, just do a simple loop.
    # - For large n, we could use SIMD to compute local prefix sums within
    #   a vector, but the dependency chain makes full vectorization hard.
    #
    # Actually, with AVX2, we can't easily do prefix sums in parallel because
    # each element depends on all previous ones. The best we can do without
    # significant overhead is process elements one at a time, or use a more
    # sophisticated approach.
    #
    # Let's go with a clean, straightforward implementation that handles
    # edge cases and uses scalar code for the prefix sum, which is correct
    # and simple. We'll unroll slightly for performance.

    # Save callee-saved registers if we use them
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # a
    movq    %rdx, %r14      # out

    # If n == 0, just return (though the spec says n >= 1, be safe)
    testq   %r12, %r12
    jle     .Ldone

    xorq    %rax, %rax      # s = 0 (running sum)
    xorq    %rcx, %rcx      # i = 0

.Lloop:
    cmpq    %rcx, %r12
    jge     .Ldone

    # Load a[i]
    movq    (%r13,%rcx,8), %rbx

    # s += a[i]
    addq    %rbx, %rax

    # out[i] = s
    movq    %rax, (%r14,%rcx,8)

    # i++
    incq    %rcx
    jmp     .Lloop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size prefix_sum, .-prefix_sum
