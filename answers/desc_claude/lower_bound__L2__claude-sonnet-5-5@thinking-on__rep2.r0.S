    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq %rbx
    xorl %r9d, %r9d            # t = 0
.Louter:
    cmpq %rdx, %r9
    jae .Lexit
    movq (%rcx,%r9,8), %r10    # key
    movq %rsi, %r11            # base = sorted
    movq %rdi, %rax            # len = n
.Linner:
    cmpq $1, %rax
    jbe .Lfinal
    movq %rax, %rbx
    shrq $1, %rbx              # half
    subq %rbx, %rax            # len -= half
    leaq (%r11,%rbx,8), %rbx   # rbx = base + half (candidate base)
    cmpq %r10, -8(%rbx)        # compare base[half-1] with key
    cmovl %rbx, %r11           # if base[half-1] < key: base += half
    jmp .Linner
.Lfinal:
    xorl %ebx, %ebx
    cmpq %r10, (%r11)
    setl %bl                   # base[0] < key ? 1 : 0
    subq %rsi, %r11
    sarq $3, %r11
    addq %rbx, %r11
    movq %r11, (%r8,%r9,8)
    incq %r9
    jmp .Louter
.Lexit:
    popq %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
