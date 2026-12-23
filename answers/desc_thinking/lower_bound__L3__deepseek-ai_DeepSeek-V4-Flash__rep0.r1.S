.globl lower_bound
.text

lower_bound:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    testq   %rdx, %rdx
    jle     .Ldone

    xorl    %r9d, %r9d

.Lloop_keys:
    movq    (%rcx,%r9,8), %r10
    xorl    %r11d, %r11d
    movq    %rdi, %r12
    movq    %rdi, %r13

.Lbinary_search:
    cmpq    %r11, %r12
    jle     .Lstore

    movq    %r11, %rax
    addq    %r12, %rax
    shrq    $1, %rax

    movq    (%rsi,%rax,8), %r14
    cmpq    %r14, %r10
    jle     .Lfound_lower

    leaq    1(%rax), %r11
    jmp     .Lbinary_search

.Lfound_lower:
    movq    %rax, %r13
    movq    %rax, %r12
    jmp     .Lbinary_search

.Lstore:
    movq    %r13, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lloop_keys

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    ret
