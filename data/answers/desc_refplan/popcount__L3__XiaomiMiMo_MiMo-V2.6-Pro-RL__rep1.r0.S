# popcount: counts set bits of each 64-bit element of a[] into counts[].
#
# System V AMD64 ABI:
#   rdi = n (>= 1)          rcx = temp
#   rsi = a (unsigned long*)
#   rdx = counts (long*)    rax = current value / result
#   r8..r11 = const masks   (caller-saved, nothing preserved on stack)
#
# Only caller-saved registers are used, no stack frame is created,
# no calls are made, so no register saving is needed.

        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        # Load the SWAR constants once.
        movabsq $0x5555555555555555, %r8      # mask: 01 pairs
        movabsq $0x3333333333333333, %r9      # mask: 0011 nibbles groups
        movabsq $0x0F0F0F0F0F0F0F0F, %r10     # mask: 00001111 byte groups
        movabsq $0x0101010101010101, %r11     # multiply: horizontal sum

        # rdi = number of elements left
.Lloop:
        movq    (%rsi), %rax                  # v = a[i]
        addq    $8, %rsi

        # v = v - ((v >> 1) & 0x5555...)      -> 2-bit partial counts
        movq    %rax, %rcx
        shrq    $1, %rcx                      # logical shift (top bit keeps 0)
        andq    %r8, %rcx
        subq    %rcx, %rax

        # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)  -> 4-bit counts
        movq    %rax, %rcx
        shrq    $2, %rcx
        andq    %r9, %rcx
        andq    %r9, %rax
        addq    %rcx, %rax

        # v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F  -> 8-bit counts (bytes)
        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        andq    %r10, %rax

        # v = (v * 0x0101010101010101) >> 56  -> total in low byte
        imulq   %r11, %rax                    # 64-bit low half of product
        shrq    $56, %rax                     # unsigned shift -> 0..64

        movq    %rax, (%rdx)                  # counts[i] = result
        addq    $8, %rdx

        decq    %rdi
        jnz     .Lloop

        ret
        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
