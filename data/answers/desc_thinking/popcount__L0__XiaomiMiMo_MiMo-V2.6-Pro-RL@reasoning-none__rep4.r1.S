    .text
    .globl popcount
    .type popcount, @function
popcount:
    # Arguments:
    #   rdi = n
    #   rsi = a
    #   rdx = counts

    testq   %rdi, %rdi          # use %rdi not rdi
    jle     .Ldone

    movq    %rdi, %rcx          # rcx = counter

    # ---- prepare SWAR constants (kept in r8-r11 for reuse) ----
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    movabsq $0x0101010101010101, %r11

.Lloop:
    movq    (%rsi), %rax        # v

    # v -= (v >> 1) & 0x5555...
    movq    %rax, %rdi
    shrq    $1, %rdi
    andq    %r8, %rdi
    subq    %rdi, %rax

    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    movq    %rax, %rdi
    shrq    $2, %rdi
    andq    %r9, %rdi
    andq    %r9, %rax
    addq    %rdi, %rax

    # v = (v + (v >> 4)) & 0x0F0F...
    movq    %rax, %rdi
    shrq    $4, %rdi
    addq    %rdi, %rax
    andq    %r10, %rax

    # count = (v * 0x0101...) >> 56
    imulq   %r11, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lloop

.Ldone:
    ret
