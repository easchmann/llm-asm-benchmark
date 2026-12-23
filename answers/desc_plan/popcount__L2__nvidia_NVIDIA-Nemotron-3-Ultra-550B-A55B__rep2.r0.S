.globl popcount
.type popcount, @function
popcount:
    # Arguments per System V AMD64 ABI:
    #   %rdi = n (long)
    #   %rsi = a (const unsigned long *)
    #   %rdx = counts (long *)
    # All registers used are caller-saved; no stack frame required.

    # Compute number of 4-element chunks: chunk_count = n >> 2
    movq    %rdi, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .L_remainder

.L_chunk:
    # Load four 64-bit values from a
    movq    (%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11

    # Population count for each value
    popcnt  %r8, %r8
    popcnt  %r9, %r9
    popcnt  %r10, %r10
    popcnt  %r11, %r11

    # Store four results to counts
    movq    %r8, (%rdx)
    movq    %r9, 8(%rdx)
    movq    %r10, 16(%rdx)
    movq    %r11, 24(%rdx)

    # Advance pointers by 32 bytes (4 * 8)
    addq    $32, %rsi
    addq    $32, %rdx

    # Next chunk
    decq    %rcx
    jnz     .L_chunk

.L_remainder:
    # Remainder elements: n & 3
    movq    %rdi, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L_done

.L_rem:
    movq    (%rsi), %r8
    popcnt  %r8, %r8
    movq    %r8, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     .L_rem

.L_done:
    ret
