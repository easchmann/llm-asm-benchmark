    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    # Save masks in r8, r9, r10, r11
    movq    $0x5555555555555555, r8
    movq    $0x3333333333333333, r9
    movq    $0x0F0F0F0F0F0F0F0F, r10
    movq    $0x0101010101010101, r11

    # Main loop
.Lloop:
    movq    (rsi), rax        # v = a[i]
    # v = v - ((v >> 1) & mask1)
    movq    rax, rcx
    shrq    $1, rcx
    andq    r8, rcx
    subq    rcx, rax
    # v = (v & mask2) + ((v >> 2) & mask2)
    movq    rax, rcx
    andq    r9, rax
    shrq    $2, rcx
    andq    r9, rcx
    addq    rcx, rax
    # v = (v + (v >> 4)) & mask3
    movq    rax, rcx
    shrq    $4, rcx
    addq    rcx, rax
    andq    r10, rax
    # v = (v * multiplier) >> 56
    imulq   r11, rax
    shrq    $56, rax

    movq    rax, (rdx)        # counts[i] = v
    addq    $8, rsi
    addq    $8, rdx
    decq    rdi
    jg      .Lloop

    ret
    .size popcount, .-popcount
