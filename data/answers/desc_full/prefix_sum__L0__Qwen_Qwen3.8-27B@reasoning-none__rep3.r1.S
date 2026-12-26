    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    # Use registers for n, a, out, s, i
    mov     r12, rdi          # r12 = n
    mov     r13, rsi          # r13 = a
    mov     r14, rdx          # r14 = out
    xor     r15, r15          # r15 = s = 0
    xor     rcx, rcx          # rcx = i = 0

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

    .size prefix_sum, . - prefix_sum
