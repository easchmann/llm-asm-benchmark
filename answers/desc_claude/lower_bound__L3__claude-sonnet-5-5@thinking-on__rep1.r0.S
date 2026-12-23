    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone
    pushq   %rbx
    xorl    %r9d, %r9d              # i = 0
.Lkey_loop:
    movq    (%rcx,%r9,8), %rax      # key
    xorl    %r10d, %r10d            # base = 0
    movq    %rdi, %r11              # len = n
.Lsearch:
    testq   %r11, %r11
    jz      .Lfound
    movq    %r11, %rbx
    shrq    $1, %rbx                # half
    cmpq    %rax, (%rsi,%r10,8)     # dummy to keep flags defined
    leaq    (%r10,%rbx), %rbx_
