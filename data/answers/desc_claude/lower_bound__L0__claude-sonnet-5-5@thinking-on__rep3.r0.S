    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone
    pushq   %rbx
    xorl    %r9d, %r9d              # t = 0
.Lkey:
    movq    (%rcx,%r9,8), %r10      # k = keys[t]
    xorl    %eax, %eax              # lo = 0
    movq    %rdi, %r11              # len = n
.Lloop:
    testq   %r11, %r11
    jle     .Lstore
    movq    %r11, %rbx
    shrq    $1, %rbx                # half = len >> 1
    leaq    (%rax,%rbx), %rcx_x
.Lstore:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lkey
    popq    %rbx
.Ldone:
    ret
    .size lower_bound, .-lower_bound
