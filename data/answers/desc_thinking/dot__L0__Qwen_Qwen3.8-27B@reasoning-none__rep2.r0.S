    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments:
    # %rdi = n
    # %rsi = x
    # %rdx = y
    # Return in %xmm0

    # If n is 0, return 0.0 (but problem says n >= 1)
    # We'll handle the general case.

    testq %rdi, %rdi
    jle .Ldot_return_zero

    # Load n into a counter
    movq %rdi, %rcx       # %rcx = n (counter)

    # Initialize sum to 0.0
    xorps %xmm0, %xmm0    # %xmm0 = 0.0

.Ldot_loop:
    # Load x[i] and y[i]
    # x is at %rsi, y is at %rdx
    # i is tracked by offset; we use %rcx as remaining count
    # Current index = n - %rcx

    # We'll use %r8 and %r9 as indices or just use base + offset
    # Actually, let's use a simple approach:
    # We have %rsi pointing to x, %rdx pointing to y
    # Each iteration, we load 8 bytes from each, multiply, add, then advance pointers.

    movapd %xmm0, %xmm1   # save current sum (could just use xmm0 throughout)

    # Load x[i] into %xmm2
    movsd (%rsi), %xmm2
    # Load y[i] into %xmm3
    movsd (%rdx), %xmm3

    # Multiply
    mulsd %xmm3, %xmm2

    # Add to sum
    addsd %xmm2, %xmm0

    # Advance pointers
    addq $8, %rsi
    addq $8, %rdx

    # Decrement counter
    decq %rcx
    jnz .Ldot_loop

    # Return in %xmm0
    ret

.Ldot_return_zero:
    xorps %xmm0, %xmm0
    ret

    .size dot, .-dot
