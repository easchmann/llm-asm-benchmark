    .text

    .globl popcount
    .type popcount, @function
    .p2align 4
popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    movabsq $0x5555555555555555, %r8     # mask: 2-bit fields
    movabsq $0x3333333333333333, %r9     # mask: 4-bit fields
    movabsq $0x0F0F0F0F0F0F0F0F, %r10    # mask: 8-bit fields
    movabsq $0x0101010101010101, %r11    # horizontal-sum multiplier

    .p2align 4
.Lloop:
    movq    (%rsi), %rax                 # v = a[i]

    # v = v - ((v >> 1) & 0x55...)      -> per-2-bit popcounts
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    # v = (v & 0x33...) + ((v >> 2) & 0x33...)   -> per-4-bit popcounts
    movq    %rax, %rcx
    andq    %r9, %rcx
    shrq    $2, %rax
    andq    %r9, %rax
    addq    %rcx, %rax

    # v = (v + (v >> 4)) & 0x0F...       -> per-byte popcounts
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    # v = (v * 0x01...) >> 56            -> total popcount in byte 7
    imulq   %r11, %rax
    shrq    $56, %rax                    # logical shift, top bit is not a sign

    movq    %rax, (%rdx)                 # counts[i] = result

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
