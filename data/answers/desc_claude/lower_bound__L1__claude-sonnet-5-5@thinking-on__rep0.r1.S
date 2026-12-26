    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Lret
    pushq   %rbx
.Lquery:
    movq    (%rcx), %r10            # key
    movq    %rsi, %r11              # base = sorted
    movq    %rdi, %rax              # len = n
.Linner:
    cmpq    $1, %rax
    jbe     .Lfin
    movq    %rax, %r9
    shrq    $1, %r9                 # half = len >> 1
    leaq    (%r11,%r9,8), %rbx      # candidate base + half
    cmpq    %r10, -8(%r11,%r9,8)    # base[half-1] - key
    cmovl   %rbx, %r11              # if base[half-1] < key: base += half
    subq    %r9, %rax               # len -= half
    jmp     .Linner
.Lfin:
    xorl    %eax, %eax
    cmpq    %r10, (%r11)
    setl    %al                     # base[0] < key
    subq    %rsi, %r11
    shrq    $3, %r11
    addq    %rax, %r11
    movq    %r11, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lquery
    popq    %rbx
.Lret:
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
