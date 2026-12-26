    .text
    .globl popcount
    .type popcount, @function
popcount:
    pushq   %rbx
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11
    xorl    %ecx, %ecx
.Lloop:
    movq    (%rsi,%rcx,8), %rax
    movq    %rax, %rbx
    shrq    $1, %rbx
    andq    %r8, %rbx
    subq    %rbx, %rax
    movq    %rax, %rbx
    andq    %r9, %rax
    shrq    $2, %rbx
    andq    %r9, %rbx
    addq    %rbx, %rax
    movq    %rax, %rbx
    shrq    $4, %rbx
    addq    %rbx, %rax
    andq    %r10, %rax
    imulq   %r11, %rax
    shrq    $56, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop
    popq    %rbx
    ret
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
