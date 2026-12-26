        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        /* System V: rdi = n (remaining count), rsi = a, rdx = counts */

        movabsq $0x5555555555555555, %r8   /* step-1 mask */
        movabsq $0x3333333333333333, %r9   /* step-2 mask */
        movabsq $0x0F0F0F0F0F0F0F0F, %r10  /* step-3 mask */
        movabsq $0x0101010101010101, %r11  /* sum multiplier */

.Lloop:
        /* v = a[i] */
        movq    (%rsi), %rax

        /* v = v - ((v >> 1) & 0x5555...)  -> 2-bit counts */
        movq    %rax, %rcx
        shrq    $1, %rcx
        andq    %r8, %rcx
        subq    %rcx, %rax

        /* v = (v & 0x3333...) + ((v >> 2) & 0x3333...)  -> 4-bit counts */
        movq    %rax, %rcx
        shrq    $2, %rcx
        andq    %r9, %rcx
        andq    %r9, %rax
        addq    %rcx, %rax

        /* v = (v + (v >> 4)) & 0x0F0F...  -> 8-bit counts */
        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        andq    %r10, %rax

        /* v = (v * 0x0101...) >> 56  -> total in [0, 64] */
        imulq   %r11, %rax
        shrq    $56, %rax

        /* counts[i] = v */
        movq    %rax, (%rdx)

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lloop

        ret

        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
