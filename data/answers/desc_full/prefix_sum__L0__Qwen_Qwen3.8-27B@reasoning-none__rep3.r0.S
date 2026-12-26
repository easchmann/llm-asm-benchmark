    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out
    # r12 = n
    # r13 = a
    # r14 = out
    # r15 = s (accumulator)
    # rcx = loop counter i

    mov     r12, rdi          # n
    mov     r13, rsi          # a
    mov     r14, rdx          # out
    xor     r15, r15          # s = 0
    xor     rcx, rcx          # i = 0

.Lloop:
    cmp     rcx, r12
    jge     .Ldone

    # s += a[i]
    mov     rax, [r13 + rcx*8]
    add     r15, rax

    # out[i] = s
    mov     [r14 + rcx*8], r15

    inc     rcx
    jmp     .Lloop

.Ldone:
    ret
