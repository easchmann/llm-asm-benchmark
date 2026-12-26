.section .text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n (count), rsi = a (input), rdx = counts (output)
    # Load 64-bit constants into caller-saved registers
    mov $0x5555555555555555, %r8    # mask for 2-bit groups
    mov $0x3333333333333333, %r9    # mask for 4-bit groups
    mov $0x0F0F0F0F0F0F0F0F, %r10   # mask for 8-bit groups
    mov $0x0101010101010101, %r11   # multiplier for horizontal sum

    test %rdi, %rdi
    jz .Lend

.Lloop:
    mov (%rsi), %rax                # load v = a[i]

    # v = v - ((v >> 1) & 0x5555555555555555)
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    # v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rcx
    and %r9, %rax
    add %rcx, %rax

    # v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    # v = (v * 0x0101010101010101) >> 56
    imul %r11, %rax
    shr $56, %rax

    mov %rax, (%rdx)                # store counts[i]

    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lloop

.Lend:
    ret
.size popcount, .-popcount
