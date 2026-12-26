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

.L_loop:
    testq   r12, r12
    je      .L_done

    # Load one 64-bit value
    movq    r15, (r13)
    addq    $8, r13

    # Software popcount for 64-bit value in r15
    # Save original
    movq    r9, r15

    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    shrq    $1, r9
    andq    $0x5555555555555555, r9
    subq    r9, r15

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movq    r9, r15
    shrq    $2, r9
    andq    $0x3333333333333333, r9
    andq    $0x3333333333333333, r10
    # r10 = r15 & 0x3333333333333333
    # r9 = (r15 >> 2) & 0x3333333333333333
    addq    r9, r10
    movq    r15, r10

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    r9, r15
    shrq    $4, r9
    addq    r9, r15
    andq    $0x0F0F0F0F0F0F0F0F, r15

    # Step 4: x = x + (x >> 8)
    movq    r9, r15
    shrq    $8, r9
    addq    r9, r15

    # Step 5: x = x + (x >> 16)
    movq    r9, r15
    shrq    $16, r9
    addq    r9, r15

    # Step 6: x = x + (x >> 32)
    movq    r9, r15
    shrq    $32, r9
    addq    r9, r15

    # Result is in lower 7 bits
    andq    $0x7F, r15

    # Store result
    movq    r15, (r14)
    addq    $8, r14

    decq    r12
    jmp     .L_loop

.L_done:
    ret

    .section .note.GNU-stack,"",@progbits
