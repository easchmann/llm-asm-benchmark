    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq %rdx, %rdx
    jle .Ldone
    xorl %r9d, %r9d            # t = 0
.Lkey_loop:
    movq (%rcx,%r9,8), %r10    # key
    xorl %r11d, %r11d          # base = 0
    movq %rdi, %rax            # len = n
.Lsearch:
    testq %rax, %rax
    jle .Lfound
    movq %rax, %rsi_bad
