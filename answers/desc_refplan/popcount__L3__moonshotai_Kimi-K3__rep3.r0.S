    .text
    .globl  popcount
    .type   popcount, @function
popcount:
    # Load constants once (only caller-saved registers are used)
    movabs  $0x5555555555555555, %r8
    movabs  $0x3333333333333333, %r9
    movabs  $0x0F0F0F0F0F0F0F0F, %r10
    movabs  $0x0101010101010101, %r11

    # n >= 1, so a do-while loop is safe
.Lloop:
    mov     (%rsi), %rax          # v = a[i]

    mov     %rax, %rcx            # v -= (v >> 1) & 0x5555...
    shr     $1, %rcx
    and     %r8, %rcx
    sub     %rcx, %rax

    mov     %rax, %rcx            # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    shr     $2, %rcx
    and     %r9, %rax
    and     %r9, %rcx
    add     %rcx, %rax

    mov     %rax, %rcx            # v = (v + (v >> 4)) & 0x0F0F...
    shr     $4, %rcx
    add     %rcx, %rax
    and     %r10, %rax

    imul    %r11, %rax            # v = (v * 0x0101...) >> 56
    shr     $56, %rax

    mov     %rax, (%rdx)          # counts[i] = v
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lloop

    ret
    .size   popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
