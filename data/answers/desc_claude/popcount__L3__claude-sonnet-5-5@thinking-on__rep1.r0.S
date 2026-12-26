    .text
    .globl popcount
    .type popcount, @function
popcount:
    xorl    %ecx, %ecx
    movabsq $0x5555555555555555, %r9
    movabsq $0x3333333333333333, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %r11
1:
    movq    (%rsi,%rcx,8), %rax
    movq    %rax, %r8
    shrq    $1, %r8
    andq    %r9, %r8
    subq    %r8, %rax
    movq    %rax, %r8
    andq    %r10, %rax
    shrq    $2, %r8
    andq    %r10, %r8
    addq    %r8, %rax
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    andq    %r11, %rax
    movq    %rax, %r8
    shrq    $8, %r8
    addq    %r8, %rax
    movq    %rax, %r8
    shrq    $16, %r8
    addq    %r8, %rax
    movq    %rax, %r8
    shrq    $32, %r8
    addq    %r8, %rax
    andl    $0xff, %eax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      1b
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
