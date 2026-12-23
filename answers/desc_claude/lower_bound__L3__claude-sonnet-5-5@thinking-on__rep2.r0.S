    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Lret
    xorl    %eax, %eax              # i = 0
.Lkey:
    movq    (%rcx,%rax,8), %r11     # key
    xorl    %r9d, %r9d              # lo = 0
    movq    %rdi, %r10              # len = n
.Lsearch:
    testq   %r10, %r10
    jz      .Ldone
    movq    %r10, %rdx
    shrq    $1, %rdx
    jmp     .Lsearch
.Ldone:
    movq    %r9, (%r8,%rax,8)
    incq    %rax
    jmp     .Lkey
.Lret:
    ret
    .size lower_bound, .-lower_bound
