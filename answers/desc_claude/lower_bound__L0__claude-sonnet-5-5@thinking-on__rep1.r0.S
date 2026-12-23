    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Lret
    pushq   %rbx
.Lkey_loop:
    movq    (%rcx), %r10        # key
    xorl    %eax, %eax          # base index
    movq    %rdi, %r9           # len = n
    cmpq    $1, %r9
    jbe     .Lfinal
.Linner:
    movq    %r9, %r11
    shrq    $1, %r11            # half
    subq    %r11, %r9           # len -= half
    leaq    -1(%rax,%r11), %rbx # probe index
    cmpq    %r10, (%rsi,%rbx,8) # sorted[probe] - key
    leaq    (%rax,%r11), %rbx   # candidate base
    cmovlq  %rbx, %rax          # if sorted[probe] < key
    cmpq    $1, %r9
    ja      .Linner
.Lfinal:
    cmpq    %r10, (%rsi,%rax,8) # sorted[base] - key
    setl    %bl
    movzbl  %bl, %ebx
    addq    %rbx, %rax
    movq    %rax, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lkey_loop
    popq    %rbx
.Lret:
    ret
    .size lower_bound, .-lower_bound
