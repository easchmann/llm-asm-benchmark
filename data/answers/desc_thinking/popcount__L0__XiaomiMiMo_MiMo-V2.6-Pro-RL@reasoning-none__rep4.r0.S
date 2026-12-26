    .text
    .globl popcount
    .type popcount, @function
popcount:
    # Arguments:
    #   rdi = n
    #   rsi = a        (pointer to unsigned long)
    #   rdx = counts   (pointer to long)

    # Check if n is <= 0 (though problem says n >= 1, good for safety)
    testq   rdi, rdi
    jle     .Ldone

    movq    %rdi, %rcx          # rcx = n (counter)

    # Prepare the constant 0x5555555555555555 in XMM1 for SSE2 SWAR approach
    movabsq $0x5555555555555555, %r8
    movq    %r8, %xmm1
    punpcklqdq %xmm1, %xmm1     # Duplicate to 128-bit

    # Prepare the constant 0x3333333333333333 in XMM2
    movabsq $0x3333333333333333, %r8
    movq    %r8, %xmm2
    punpcklqdq %xmm2, %xmm2

    # Prepare the constant 0x0F0F0F0F0F0F0F0F in XMM3
    movabsq $0x0F0F0F0F0F0F0F0F, %r8
    movq    %r8, %xmm3
    punpcklqdq %xmm3, %xmm3

    # Prepare the constant 0x0101010101010101 in XMM4
    movabsq $0x0101010101010101, %r8
    movq    %r8, %xmm4
    punpcklqdq %xmm4, %xmm4

.Lloop:
    # Load v
    movq    (%rsi), %r8

    # --- SWAR Popcount ---
    # v = v - ((v >> 1) & 0x5555555555555555)
    movq    %r8, %r9
    shrq    $1, %r9
    movabsq $0x5555555555555555, %r10
    andq    %r10, %r9
    subq    %r9, %r8

    # v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
    movq    %r8, %r9
    shrq    $2, %r9
    movabsq $0x3333333333333333, %r10
    andq    %r10, %r9
    andq    %r10, %r8
    addq    %r9, %r8

    # v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    %r8, %r9
    shrq    $4, %r9
    addq    %r9, %r8
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    andq    %r10, %r8

    # return (v * 0x0101010101010101) >> 56
    movabsq $0x0101010101010101, %r10
    imulq   %r10, %r8
    shrq    $56, %r8

    # Store count
    movq    %r8, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lloop

.Ldone:
    ret
