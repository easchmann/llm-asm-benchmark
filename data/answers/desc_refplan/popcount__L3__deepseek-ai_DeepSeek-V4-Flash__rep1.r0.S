    .text
    .globl popcount
popcount:
    # rdi = n, rsi = a, rdx = counts
    # use r8-r11 for constants
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

.Lloop:
    test %rdi, %rdi
    jz .Ldone

    # Load v = a[i]
    mov (%rsi), %rax

    # v = v - ((v >> 1) & 0x555...)
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    # v = (v & 0x333...) + ((v >> 2) & 0x333...)
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rcx
    and %r9, %rax
    add %rcx, %rax

    # v = (v + (v >> 4)) & 0x0F0F...
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    # v = (v * 0x0101...) >> 56
    imul %r11, %rax
    shr $56, %rax

    # store count
    mov %rax, (%rdx)

    # advance
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jmp .Lloop

.Ldone:
    ret
