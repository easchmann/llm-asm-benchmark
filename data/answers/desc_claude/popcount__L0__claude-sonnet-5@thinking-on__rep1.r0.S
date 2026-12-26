    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    xor     %rcx, %rcx                     # i = 0
    movabs  $0x5555555555555555, %r9       # mask1
    movabs  $0x3333333333333333, %r10      # mask2
    movabs  $0x0f0f0f0f0f0f0f0f, %r11      # mask3

.Lloop:
    mov     (%rsi,%rcx,8), %rax            # v = a[i]

    mov     %rax, %r8
    shr     $1, %r8
    and     %r9, %r8
    sub     %r8, %rax                      # v = v - ((v>>1) & mask1)

    mov     %rax, %r8
    shr     $2, %r8
    and     %r10, %r8
    and     %r10, %rax
    add     %r8, %rax                      # v = (v & mask2) + ((v>>2) & mask2)

    mov     %rax, %r8
    shr     $4, %r8
    add     %r8, %rax
    and     %r11, %rax                     # v = (v + (v>>4)) & mask3

    movabs  $0x0101010101010101, %r8
    imul    %r8, %rax
    shr     $56, %rax                      # c = (v * mask4) >> 56

    mov     %rax, (%rdx,%rcx,8)            # counts[i] = c

    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lloop

    ret

    .size popcount, .-popcount
