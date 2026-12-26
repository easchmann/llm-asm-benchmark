.text
.globl popcount
.type popcount,@function
popcount:
    mov %rsi, %r8     # r8 = a pointer
    mov %rdx, %r9     # r9 = counts pointer
    mov %rdi, %r10    # r10 = remaining count (n)

    movabs $0x5555555555555555, %rdx   # c1
    movabs $0x3333333333333333, %rsi   # c2
    movabs $0x0f0f0f0f0f0f0f0f, %rdi   # c3
    movabs $0x0101010101010101, %r11   # c4

.Lloop:
    mov (%r8), %rax         # v = a[i]

    mov %rax, %rcx
    shr $1, %rcx
    and %rdx, %rcx           # (v>>1) & c1
    sub %rcx, %rax           # v -= (v>>1)&c1

    mov %rax, %rcx
    shr $2, %rcx
    and %rsi, %rcx           # (v>>2) & c2
    and %rsi, %rax           # v & c2
    add %rcx, %rax           # v = (v&c2) + ((v>>2)&c2)

    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax           # v + (v>>4)
    and %rdi, %rax           # & c3

    imul %r11, %rax          # v * c4
    shr $56, %rax            # top byte = popcount

    mov %rax, (%r9)          # counts[i] = popcount

    add $8, %r8
    add $8, %r9
    dec %r10
    jnz .Lloop

    ret
.size popcount, .-popcount
