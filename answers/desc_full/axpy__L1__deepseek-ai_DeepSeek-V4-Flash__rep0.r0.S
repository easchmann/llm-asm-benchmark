    .text
    .globl axpy
    .type axpy, @function
axpy:
    # n in %rdi, a in %xmm0, x in %rsi, y in %rdx
    # We need to process n doubles, but we can use SSE2/AVX for vectorization.
    # Check if n >= 4 to use vectorized loops. If not, scalar.
    cmp $4, %rdi
    jl .scalar_loop

    # Vectorized loop using SSE2 (or AVX for 4 doubles at a time with 128-bit).
    # Since we only have SSE2 guaranteed, we'll use SSE2 with 2 doubles per iteration.
    # But we can also use AVX if available. We'll do a simple SSE2 loop for clarity.
    # Convert n to number of 2-double pairs.
    mov %rdi, %rax
    shr $1, %rax          # n/2 pairs
    and $1, %rdi          # remainder (n odd?) - actually we'll keep original in r8

    # Save original n and compute pairs count
    mov %rdi, %r8         # remainder (0 or 1)
    mov %rdi, %rcx        # we use rcx for remainder later, but we need n for scalar remainder
    # We'll use: n_pairs = n/2, remainder = n%2
    mov %rdi, %r9         # save n for later
    shr $1, %r9           # r9 = n/2
    # r9 = number of pairs, r8 = remainder (0/1)
    test %r9, %r9
    je .scalar_loop        # if no pairs, scalar

    # SSE2 loop over pairs
1:
    movupd (%rsi), %xmm1   # load x[i], x[i+1]
    movupd (%rdx), %xmm2   # load y[i], y[i+1]
    mulpd %xmm0, %xmm1     # a*x
    addpd %xmm2, %xmm1     # a*x + y
    movupd %xmm1, (%rdx)   # store back
    add $16, %rsi          # advance x
    add $16, %rdx          # advance y
    dec %r9
    jne 1b

    # Handle remainder (if any)
    test %r8, %r8
    je .done
    # scalar element at position n-1 (since pairs processed 0..pairs-1)
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx)
    jmp .done

.scalar_loop:
    # n in %rdi, process one by one
    xor %eax, %eax
.loop:
    test %rdi, %rdi
    je .done
    movsd (%rsi,%rax,8), %xmm1  # x[i]
    movsd (%rdx,%rax,8), %xmm2  # y[i]
    mulsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx,%rax,8)
    inc %rax
    dec %rdi
    jmp .loop

.done:
    ret
    .size axpy, .-axpy
