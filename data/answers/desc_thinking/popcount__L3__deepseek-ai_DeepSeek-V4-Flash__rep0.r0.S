    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Function prologue
    pushq   %rbp
    movq    %rsp, %rbp

    # Save callee-saved registers we intend to use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    #   rdi = n (long)
    #   rsi = a (const unsigned long*)
    #   rdx = counts (long*)

    # We'll process in chunks of 8 (AVX2) for speed, remainder scalar.
    movq    %rdi, %r10          # r10 = n (copy)
    xorl    %r11d, %r11d        # r11 = i (index)

    # Loop over full 8-element blocks
    movq    %r10, %rax
    shrq    $3, %rax            # rax = n / 8
    testq   %rax, %rax
    je      .Lscalar_loop

    # Main AVX2 loop
.Lvector_loop:
    vmovdqu (%rsi,%r11,8), %ymm0    # load 8 elements from a
    # We'll need to compute popcount for each 64-bit lane.
    # Approach: use popcnt instruction via SSE2 for each 64-bit value.
    # Or use vpshufb based nibble LUT but that's more complex; popcnt is simpler.
    # We'll do scalar popcnt on each lane, but AVX2 gives us 4 at a time.

    vextracti128 $0, %ymm0, %xmm1
    vextracti128 $1, %ymm0, %xmm2

    # Process first 4 (xmm1) and second 4 (xmm2) using scalar popcnt
    # We can use movq to extract each 64-bit and popcnt.
    # For simplicity, we'll do that, but note that popcnt (SSE4.2) is available.

    movq    %xmm1, %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx,%r11,8)

    pextrq  $1, %xmm1, %rax
    popcnt  %rax, %rax
    movq    %rax, 8(%rdx,%r11,8)

    pextrq  $2, %xmm1, %rax
    popcnt  %rax, %rax
    movq    %rax, 16(%rdx,%r11,8)

    pextrq  $3, %xmm1, %rax
    popcnt  %rax, %rax
    movq    %rax, 24(%rdx,%r11,8)

    movq    %xmm2, %rax
    popcnt  %rax, %rax
    movq    %rax, 32(%rdx,%r11,8)

    pextrq  $1, %xmm2, %rax
    popcnt  %rax, %rax
    movq    %rax, 40(%rdx,%r11,8)

    pextrq  $2, %xmm2, %rax
    popcnt  %rax, %rax
    movq    %rax, 48(%rdx,%r11,8)

    pextrq  $3, %xmm2, %rax
    popcnt  %rax, %rax
    movq    %rax, 56(%rdx,%r11,8)

    addq    $8, %r11
    subq    $1, %rax            # Decrement block counter
    jne     .Lvector_loop

.Lscalar_loop:
    # Handle remainder (0..7 elements)
    movq    %r10, %rax
    andq    $7, %rax            # remainder count
    testq   %rax, %rax
    je      .Ldone

.Lscalar_rem:
    movq    (%rsi,%r11,8), %rcx
    popcnt  %rcx, %rcx
    movq    %rcx, (%rdx,%r11,8)
    incq    %r11
    decq    %rax
    jne     .Lscalar_rem

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    # Function epilogue
    leave
    ret
    .size popcount, .-popcount
