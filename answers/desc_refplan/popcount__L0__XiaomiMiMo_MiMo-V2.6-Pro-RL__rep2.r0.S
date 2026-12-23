    .text
    .globl  popcount
    .type   popcount, @function
popcount:
    # rdi = n (elements remaining), rsi = a, rdx = counts
    movabsq $0x5555555555555555, %r8      # 2-bit  mask
    movabsq $0x3333333333333333, %r9      # 4-bit  mask
    movabsq $0x0F0F0F0F0F0F0F0F, %r10     # 8-bit  mask
    movabsq $0x0101010101010101, %r11     # byte-sum multiplier

    testq   %rdi, %rdi
    jz      .Ldone

    .p2align 4
.Lloop:
    movq    (%rsi), %rax                  # v = a[i]

    # v = v - ((v >> 1) & 0x5555...)       -> 2-bit counters
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)  -> 4-bit counters
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rcx
    andq    %r9, %rax
    addq    %rcx, %rax

    # v = (v + (v >> 4)) & 0x0F0F...       -> 8-bit counters
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    # total = (v * 0x0101...) >> 56        -> top byte holds the sum (0..64)
    imulq   %r11, %rax                    # two-operand form: keeps rdx intact
    shrq    $56, %rax

    movq    %rax, (%rdx)                  # counts[i] = total

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret

    .size   popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
