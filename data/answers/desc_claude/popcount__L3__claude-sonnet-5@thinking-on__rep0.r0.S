    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    test    rdi, rdi
    jle     .Ldone

    xor     rcx, rcx            # loop index i = 0

.Lloop:
    mov     r8, (rsi,rcx,8)     # x = a[i]

    # x = x - ((x >> 1) & 0x5555555555555555)
    mov     r9, r8
    shr     r9, 1
    movabs  rax, 0x5555555555555555
    and     r9, rax
    sub     r8, r9

    # x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movabs  rax, 0x3333333333333333
    mov     r10, r8
    and     r10, rax
    shr     r8, 2
    and     r8, rax
    add     r8, r10

    # x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f
    mov     r9, r8
    shr     r9, 4
    add     r8, r9
    movabs  rax, 0x0f0f0f0f0f0f0f0f
    and     r8, rax

    # x = (x * 0x0101010101010101) >> 56
    movabs  rax, 0x0101010101010101
    imul    r8, rax
    shr     r8, 56

    mov     (rdx,rcx,8), r8     # counts[i] = popcount

    inc     rcx
    cmp     rcx, rdi
    jl      .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
