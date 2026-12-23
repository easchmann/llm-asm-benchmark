    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone
    xorl    %r9d, %r9d              # t = 0
.Lquery:
    movq    (%rcx,%r9,8), %r10      # key
    xorl    %r11d, %r11d            # lo = 0
    movq    %rdi, %rax              # len = n
.Lloop:
    testq   %rax, %rax
    jle     .Lend
    shrq    $1, %rax                # half = len>>1 (len is recomputed below)
    leaq    (%r11,%rax,1), %rsi_bad
