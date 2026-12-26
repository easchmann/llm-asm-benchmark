    .text
    .globl popcount
popcount:
    // rdi = n, rsi = a, rdx = counts
    // We will use rax (v), rcx (temp), r8-r11 for constants

    // Load constants
    movabs $0x5555555555555555, %r8   // mask for 2-bit groups
    movabs $0x3333333333333333, %r9   // mask for 4-bit groups
    movabs $0x0F0F0F0F0F0F0F0F, %r10  // mask for 8-bit groups
    movabs $0x0101010101010101, %r11  // multiplier for 8-bit → total

.Lloop:
    // while (rdi > 0)
    test %rdi, %rdi
    jz .Ldone

    // v = *a
    movq (%rsi), %rax

    // v = v - ((v >> 1) & 0x5555555555555555)
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    // v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
    movq %rax, %rcx          // copy v
    shrq $2, %rcx
    andq %r9, %rcx
    andq %r9, %rax
    addq %rcx, %rax

    // v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    // v = (v * 0x0101010101010101) >> 56
    imulq %r11, %rax
    shrq $56, %rax

    // *counts = v
    movq %rax, (%rdx)

    // Advance pointers and loop counter
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp .Lloop

.Ldone:
    ret
