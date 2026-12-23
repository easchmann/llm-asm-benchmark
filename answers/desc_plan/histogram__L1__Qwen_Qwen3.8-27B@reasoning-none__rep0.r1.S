    .text
    .globl histogram
    .type histogram, @function

histogram:
    # System V ABI:
    # %rdi = n
    # %rsi = data
    # %rdx = nbins
    # %rcx = hist

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Set up our working registers
    movq    %rdi, %r13    # r13 = n
    movq    %rsi, %r12    # r12 = data
    movq    %rdx, %r14    # r14 = nbins
    movq    %rcx, %rbx    # rbx = hist

    # Zero out the hist array
    # Total bytes to zero = nbins * 8
    # Use AVX to zero out in 32-byte chunks

    # Zero the zero vector in ymm0
    vpxor   %xmm0, %xmm0, %xmm0       # zero out xmm0

    # Ensure the upper 128 bits of ymm0 are also zeroed
    vzeroall %ymm0                      # or use vpxor with ymm0; vzeroall is simpler

    # Actually, vpxor %xmm0,%xmm0,%xmm0 only zeros xmm0 (lower 128 bits).
    # Let's use vpxor on ymm0 to be safe.
    vpxor   %ymm0, %ymm0, %ymm0        # zero the full ymm0

    # Compute total bytes
    movq    %r14, %rax
    imulq   $8, %rax                    # rax = nbins * 8 = total_bytes

    # chunks = total_bytes / 32
    movq    %rax, %rcx
    shrq    $5, %rcx                    # rcx = number of 32-byte chunks

    # remainder = total_bytes % 32
    movq    %rax, %rdx
    andq    $31, %rdx                   # rdx = remainder bytes (0-31)

    # Set up pointer for zeroing
    movq    %rbx, %rsi                  # rsi = current pointer to zero

    # Zero 32-byte chunks
.Lzero_loop:
    testq   %rcx, %rcx
    je      .Lzero_done
    vmovdqu %ymm0, 0(%rsi)
    addq    $32, %rsi
    decq    %rcx
    jmp     .Lzero_loop
.Lzero_done:

    # Zero remaining bytes (0-31 bytes)
.Lzero_tail:
    testq   %rdx, %rdx
    je      .Lzero_tail_done
    movb    $0, 0(%rsi)
    addq    $1, %rsi
    decq    %rdx
    jmp     .Lzero_tail
.Lzero_tail_done:

    # Main counting loop: for each element in data, increment hist[data[i]]
    # %r12 = data base
    # %rbx = hist base
    # %r13 = n (count of elements)

    testq   %r13, %r13
    jle     .Lcount_done       # if n <= 0, skip (though problem says n >= 1)

    movq    %r12, %rsi         # rsi = pointer to current data element

.Lcount_loop:
    # Load data[i]
    movq    0(%rsi), %rax      # rax = data[i] (the bin index)
    # Compute hist + rax * 8
    leaq    0(%rbx,%rax,8), %rcx   # rcx = &hist[data[i]]
    # Increment hist[data[i]]
    addq    $1, 0(%rcx)
    # Advance to next data element
    addq    $8, %rsi
    decq    %r13
    jne     .Lcount_loop

.Lcount_done:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

    .size histogram, .-histogram
