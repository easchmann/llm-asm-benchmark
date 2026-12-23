        .text
        .globl  popcount
        .type   popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n (used as remaining-element counter)
#   rsi = a (advanced by 8 per element)
#   rdx = counts (advanced by 8 per element)
popcount:
        movabsq $0x5555555555555555, %r8     # 2-bit field masks
        movabsq $0x3333333333333333, %r9     # 4-bit field masks
        movabsq $0x0f0f0f0f0f0f0f0f, %r10    # 8-bit field masks
        movabsq $0x0101010101010101, %r11    # horizontal sum multiplier

        testq   %rdi, %rdi
        jle     .Ldone

.Lloop:
        movq    (%rsi), %rax                 # v = a[i]
        movq    %rax, %rcx
        shrq    $1, %rcx                     # logical shift (unsigned)
        andq    %r8, %rcx
        subq    %rcx, %rax                   # v -= (v >> 1) & 0x5555...

        movq    %rax, %rcx
        shrq    $2, %rcx
        andq    %r9, %rcx                    # (v >> 2) & 0x3333...
        andq    %r9, %rax                    # v & 0x3333...
        addq    %rcx, %rax                   # 4-bit counts

        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        andq    %r10, %rax                   # 8-bit counts

        imulq   %r11, %rax                   # low 64 bits of the product
        shrq    $56, %rax                    # total popcount = top byte

        movq    %rax, (%rdx)                 # counts[i] = result
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret

        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
