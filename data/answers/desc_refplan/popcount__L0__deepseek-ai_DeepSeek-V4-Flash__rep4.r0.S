    .text
    .globl popcount
popcount:
    # rdi = n, rsi = a, rdx = counts
    # Use caller-saved registers only.

    # Preload constants
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

.Lloop:
    test %rdi, %rdi
    jz .Ldone

    movq (%rsi), %rax          # v = a[i]
    # v -= (v >> 1) & mask1
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    # v = (v & mask2) + ((v >> 2) & mask2)
    movq %rax, %rcx
    shrq $2, %rcx
    andq %r9, %rcx
    andq %r9, %rax
    addq %rcx, %rax

    # v = (v + (v >> 4)) & mask3
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    # v = (v * 0x0101010101010101) >> 56
    imulq %r11, %rax
    shrq $56, %rax

    movq %rax, (%rdx)          # counts[i] = v

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp .Lloop

.Ldone:
    ret
