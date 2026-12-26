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
    leaq    0(,%r14,8), %rax   # rax = nbins * 8

    # Use AVX to zero out in 32-byte chunks
    # We'll use ymm0 for the zero vector
    vpxor   %xmm0, %xmm0       # zero out xmm0 (and ymm0 via vpxor of same reg)
    vmovdqu %ymm0, %ymm0       # ensure ymm0 is zero (redundant but explicit)

    # Count how many 32-byte chunks we can do
    # We'll use a loop counter
    movq    %rax, %rcx         # rcx = total_bytes remaining to zero
    shrq    $5, %rcx           # rcx = number of 32-byte chunks (nbins*8 / 32 = nbins/4)
    # But we need to handle remainder properly
    # Let's redo: zero_bytes = nbins * 8
    # chunks = zero_bytes / 32 = nbins / 4
    # remainder_bytes = zero_bytes % 32

    # Re-compute cleanly
    movq    %r14, %rax
    imulq   $8, %rax           # rax = nbins * 8 = total_bytes
    movq    %rax, %rcx
    # chunks = rax >> 5 (divide by 32)
    shrq    $5, %rcx           # rcx = number of 32-byte chunks
    # remainder = rax & 31
    movq    %rax, %rdx
    andq    $31, %rdx          # rdx = remainder bytes (0-31)

    # Set up pointer for zeroing
    leaq    0(%rbx), %r12      # Wait, I used r12 for data. Let me use a different temp.
    # Actually, let me use %rsi as a temp pointer since it's caller-saved and we already saved data to r12.
    # But %rsi currently holds data. Let me use %r15 or just use %rsi after we don't need the original data pointer in rsi.
    # Actually, I'll just use the base rbx and an offset.

    # Let me restructure: use a loop with a pointer
    leaq    0(%rbx), %rsi      # rsi = current pointer to zero
    # Now zero rcx 32-byte chunks
.Lzero_loop:
    cmpq    $0, %rcx
    je      .Lzero_done
    vmovdqu %ymm0, 0(%rsi)
    addq    $32, %rsi
    decq    %rcx
    jmp     .Lzero_loop
.Lzero_done:
    # Zero remaining bytes (0-31 bytes)
    cmpq    $0, %rdx
    je      .Lzero_tail_done
    # For the remaining bytes, we can just store zeros scalarly or use a partial store
    # Simplest: store zero to each remaining byte
    leaq    0(%rsi), %rdi
.Lzero_byte_loop:
    cmpq    $0, %rdx
    je      .Lzero_tail_done
    movb    $0, 0(%rdi)
    incq    %rdi
    decq    %rdx
    jmp     .Lzero_byte_loop
.Lzero_tail_done:

    # Main counting loop: for each element in data, increment hist[data[i]]
    # %r12 = data base
    # %rbx = hist base
    # %r13 = n (count of elements)

    testq   %r13, %r13
    jle     .Lcount_done       # if n <= 0, skip (though problem says n >= 1)

    leaq    0(%r12), %rsi      # rsi = pointer to current data element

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
