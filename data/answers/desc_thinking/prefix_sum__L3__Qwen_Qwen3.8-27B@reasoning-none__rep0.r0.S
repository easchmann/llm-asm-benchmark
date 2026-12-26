    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # rdi = n
    # rsi = a
    # rdx = out

    # Save registers we will clobber
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # r12 = n
    mov    %rdi, %r12
    # r13 = a
    mov    %rsi, %r13
    # r14 = out
    mov    %rdx, %r14

    # If n == 0, we are done (but problem says n >= 1)
    # We'll handle it just in case, but the spec says n >= 1.

    # We'll use a simple loop since we need to be careful with
    # the sequential dependency. However, we can try to use
    # some SIMD for the vector parts, but prefix sum has
    # sequential dependencies.
    #
    # Actually, for prefix sum, the standard approach is:
    # 1. Compute partial sums in blocks using SIMD
    # 2. Sequentially add block offsets
    #
    # But given the constraints and the fact that n is runtime,
    # let's implement a straightforward but reasonably optimized
    # scalar loop first, then consider SIMD.
    #
    # A simple scalar implementation:
    # for i in 0..n-1:
    #     if i == 0: sum = a[0]
    #     else: sum += a[i]
    #     out[i] = sum
    #
    # Let's do a simple scalar loop.

    # Check if n <= 0
    cmp    $0, %r12
    jle    .Ldone

    # Initialize
    mov    $0, %r15          # i = 0
    mov    $0, %rbx          # running_sum = 0

.Lloop:
    # Load a[i]
    mov    (%r13,%r15,8), %rax
    # Add to running sum
    add    %rax, %rbx
    # Store to out[i]
    mov    %rbx, (%r14,%r15,8)
    # Increment i
    inc    %r15
    # Check if done
    cmp    %r12, %r15
    jl     .Lloop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size prefix_sum, .-prefix_sum
