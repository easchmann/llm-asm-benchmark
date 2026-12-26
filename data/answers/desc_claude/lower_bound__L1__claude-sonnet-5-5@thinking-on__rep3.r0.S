    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq %rdx, %rdx
    jle .Ldone
    pushq %rbx
    pushq %r12
    xorl %r12d, %r12d          # t = 0
.Lquery:
    movq (%rcx,%r12,8), %r9    # key
    xorl %r10d, %r10d          # base = 0
    movq %rdi, %r11            # len = n
    cmpq $1, %r11
    jbe .Lfinal
.Lloop:
    movq %r11, %rax
    shrq $1, %rax              # half
    leaq -1(%r10,%rax), %rbx   # probe index
    cmpq %r9, (%rsi,%rbx,8)    # sorted[probe] vs key
    jge .Lskip                 # sorted >= key: no move
    addq %rax, %r10            # base += half
.Lskip:
    subq %rax, %r11            # len -= half
    cmpq $1, %r11
    ja .Lloop
.Lfinal:
    xorl %eax, %eax
    cmpq %r9, (%rsi,%r10,8)    # sorted[base] < key ?
    setl %al
    addq %r10, %rax
    movq %rax, (%r8,%r12,8)
    incq %r12
    cmpq %rdx, %r12
    jb .Lquery
    popq %r12
    popq %rbx
.Ldone:
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
