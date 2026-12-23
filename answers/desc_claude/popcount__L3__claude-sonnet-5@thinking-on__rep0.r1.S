    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    test    %rdi, %rdi
    jle     .Ldone

    xor     %rcx, %rcx            # loop index i = 0

.Lloop:
    mov     (%rsi,%rcx,8), %r8     # x = a[i]

    # x = x - ((x >> 1) & 0x5555555555555555)
    mov     %r8, %r9
    shr     $1, %r9
    movabs  $0x5555555555555555, %rax
    and     %rax, %r9
    sub     %r9, %r8

    # x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movabs  $0x3333333333333333, %rax
    mov     %r8, %r10
    and     %rax, %r10
    shr     $2, %r8
    and     %rax, %r8
    add     %r10, %r8

    # x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f
    mov     %r8, %r9
    shr     $4, %r9
    add     %r9, %r8
    movabs  $0x0f0f0f0f0f0f0f0f, %rax
    and     %rax, %r8

    # x = (x * 0x0101010101010101) >> 56
    movabs  $0x0101010101010101, %rax
    imul    %rax, %r8
    shr     $56, %r8

    mov     %r8, (%rdx,%rcx,8)     # counts[i] = popcount

    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
