    .text
    .globl popcount
    .type popcount, @function
    .size popcount, .-popcount

popcount:
    # System V ABI:
    #   rdi = n
    #   rsi = a (const unsigned long *)
    #   rdx = counts (long *)

    movq    r12, rdi          # r12 = n
    movq    r13, rsi          # r13 = a
    movq    r14, rdx          # r14 = counts

    testq   r12, r12
    je      .L_done

    # Use scalar popcnt instructions if available? 
    # Since we can't rely on popcnt, use the standard bit manipulation.
    # However, the error in the previous attempt was due to missing 'q' suffixes
    # for 64-bit scalar operations and incorrect YMM instruction syntax.
    # 
    # Let's simplify: use a simple loop with the classic software popcount for a single 64-bit integer.
    # This is safer and avoids complex YMM mask loading issues.
    # Given n can be large, this might be slow, but it is correct.
    # To optimize slightly, we can unroll the loop.

.L_loop:
    testq   r12, r12
    je      .L_done

    # Load one 64-bit value
    movq    r15, [r13]
    addq    r13, $8

    # Software popcount for r15
    # x = x - ((x >> 1) & 0x5555555555555555)
    movq    r9, r15
    shrq    r9, $1
    andq    r9, $0x5555555555555555
    subq    r15, r9

    # x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movq    r10, r15
    shrq    r10, $2
    andq    r10, $0x3333333333333333
    andq    r11, r15, $0x3333333333333333
    addq    r15, r11
    addq    r15, r10

    # x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    r9, r15
    shrq    r9, $4
    addq    r15, r9
    andq    r15, $0x0F0F0F0F0F0F0F0F

    # x = x + (x >> 8)
    movq    r9, r15
    shrq    r9, $8
    addq    r15, r9

    # x = x + (x >> 16)
    movq    r9, r15
    shrq    r9, $16
    addq    r15, r9

    # x = x + (x >> 32)
    movq    r9, r15
    shrq    r9, $32
    addq    r15, r9

    # result = x & 0x7F
    andq    r15, $0x7F

    # Store result
    movq    [r14], r15
    addq    r14, $8

    decq    r12
    jmp     .L_loop

.L_done:
    ret

    .section .note.GNU-stack,"",@progbits
