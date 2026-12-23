    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone
    pushq   %rbx
    pushq   %r12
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
    leaq    (%rax,%rbx), %r12       # mid = lo + half
    cmpq    %r10, (%rsi,%r12,8)     # sorted[mid] - k
    jl      .Lless
    movq    %rbx, %r11              # len = half
    jmp     .Lloop
.Lless:
    leaq    1(%r12), %rax           # lo = mid + 1
    subq    %rbx, %r11
    decq    %r11                    # len -= half + 1
    jmp     .Lloop
.Lstore:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lkey
    popq    %r12
    popq    %rbx
.Ldone:
    ret
    .size lower_bound, .-lower_bound
