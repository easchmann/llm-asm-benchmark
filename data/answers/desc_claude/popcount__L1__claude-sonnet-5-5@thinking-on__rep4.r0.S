    .text
    .globl popcount
    .type popcount, @function
popcount:
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    xorl    %ecx, %ecx
1:
    movq    (%rsi,%rcx,8), %rax
    movq    %rax, %r11
    shrq    $1, %r11
    andq    %r8, %r11
    subq    %r11, %rax
    movq    %rax, %r11
    andq    %r9, %rax
    shrq    $2, %r11
    andq    %r9, %r11
    addq    %r11, %rax
    movq    %rax, %r11
    shrq    $4, %r11
    addq    %r11, %rax
    andq    %r10, %rax
    movabsq $0x0101010101010101, %r11
    imulq   %r11, %rax
    shrq    $56, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      1b
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
