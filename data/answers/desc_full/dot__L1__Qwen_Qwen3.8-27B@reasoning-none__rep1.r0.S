.text
.globl dot
.type dot, @function

dot:
    # System V calling convention:
    # %rdi = n (long)
    # %rsi = x (const double*)
    # %rdx = y (const double*)
    # Return in %xmm0

    # Save n to a local variable register
    # We'll use %rax for loop counter/remaining elements

    movq    %rdi, %rax          # %rax = n (remaining elements)

    # Check if n is 0 (though problem says n >= 1, be safe)
    testq   %rax, %rax
    je      .Lend

    # Zero out the accumulator
    xorps   %xmm0, %xmm0        # s = 0.0

    # We'll process 2 doubles per iteration using SSE2
    # 2 doubles = 16 bytes = one 128-bit register load

    # Main loop: process pairs of elements
    # Use a counter for pairs
    movq    %rax, %rcx          # %rcx = remaining pairs counter (n/2)
    sarq    $1, %rcx            # %rcx = n >> 1 (number of pairs)

    # If there's an odd element, we handle it at the end
    # Actually, let's just do a simple loop processing 2 at a time,
    # then handle the leftover if any.

    # Let's restructure: use %rax as the remaining count (in elements)
    # and process 2 at a time when possible.

    movq    %rdi, %rax          # %rax = n (remaining elements)

    # Align? Not strictly necessary for SSE2 scalar/pair ops.
    # We'll just do simple indexing.

.Lloop:
    cmpq    $2, %rax
    jl      .Ltail              # if less than 2 elements left, go to tail

    # Load 2 doubles from x
    movapd  (%rsi), %xmm1       # load x[i], x[i+1]
    # Load 2 doubles from y
    movapd  (%rdx), %xmm2       # load y[i], y[i+1]

    # Multiply
    mulpd   %xmm2, %xmm1        # xmm1 = x[i]*y[i], x[i+1]*y[i+1]

    # Add to accumulator
    addpd   %xmm1, %xmm0        # s += x[i]*y[i], s += x[i+1]*y[i+1]

    # Advance pointers by 16 bytes (2 doubles)
    addq    $16, %rsi
    addq    $16, %rdx

    # Decrement remaining by 2
    subq    $2, %rax

    # Loop if more elements
    cmpq    $2, %rax
    jge     .Lloop

.Ltail:
    # If there's one element left
    testq   %rax, %rax
    je      .Lend

    # Process single element
    movsd   (%rsi), %xmm1       # load x[n-1]
    movsd   (%rdx), %xmm2       # load y[n-1]
    mulsd   %xmm2, %xmm1        # xmm1 = x[n-1] * y[n-1]
    addsd   %xmm1, %xmm0        # s += x[n-1] * y[n-1]

.Lend:
    # Result is in %xmm0
    ret

.size dot, .-dot

.section .note.GNU-stack,"",@progbits
