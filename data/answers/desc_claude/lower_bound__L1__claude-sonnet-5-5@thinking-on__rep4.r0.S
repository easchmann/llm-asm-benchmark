    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq   %rbx
    pushq   %r12
    testq   %rdx, %rdx
    jle     .Ldone
    xorl    %r9d, %r9d              # t = 0
.Lquery:
    movq    (%rcx,%r9,8), %r10      # key
    xorl    %r11d, %r11d            # base = 0
    movq    %rdi, %rax              # len = n
.Lloop:
    testq   %rax, %rax
    jz      .Lend
    movq    %rax, %rbx
    shrq    $1, %rbx                # half
    leaq    (%r11,%rbx), %r12       # mid = base + half
    cmpq    %r10, (%rsi,%r12,8)     # sorted[mid] vs key
    jl      .Lless
    movq    %rbx, %rax              # len = half
    jmp     .Lloop
.Lless:
    leaq    1(%r12), %r11           # base = mid + 1
    subq    %rbx, %rax
    decq    %rax                    # len = len - half - 1
    jmp     .Lloop
.Lend:
    movq    %r11, (%r8,%r9,8)       # idx[t] = base
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lquery
.Ldone:
    popq    %r12
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
