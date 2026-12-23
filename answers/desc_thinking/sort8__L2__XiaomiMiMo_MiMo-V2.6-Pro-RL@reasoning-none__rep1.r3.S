        .text
        .globl  sort8
        .type   sort8, @function

sort8:
        testq   %rdi, %rdi
        jle     .Ldone
        movq    %rsi, %rcx
        leaq    (%rsi,%rdi,8), %r8
.Lblock:
        movq    $7, %r12
.Lpass:
        movq    0(%rcx),%rax
        movq    8(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r10
        movq    %rdx,%r11
        cmovgq  %rdx,%r10
        cmovgq  %rax,%r11
        movq    %r10,0(%rcx)
        movq    %r11,8(%rcx)
        movq    8(%rcx),%rax
        movq    16(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r10
        movq    %rdx,%r11
        cmovgq  %rdx,%r10
        cmovgq  %rax,%r11
        movq    %r10,8(%rcx)
        movq    %r11,16(%rcx)
        movq    16(%rcx),%rax
        movq    24(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r10
        movq    %rdx,%r11
        cmovgq  %rdx,%r10
        cmovgq  %rax,%r11
        movq    %r10,16(%rcx)
        movq    %r11,24(%rcx)
        movq    24(%rcx),%rax
        movq    32(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r10
        movq    %rdx,%r11
        cmovgq  %rdx,%r10
        cmovgq  %rax,%r11
        movq    %r10,24(%rcx)
        movq    %r11,32(%rcx)
        movq    32(%rcx),%rax
        movq    40(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r10
        movq    %rdx,%r11
        cmovgq  %rdx,%r10
        cmovgq  %rax,%r11
        movq    %r10,32(%rcx)
        movq    %r11,40(%rcx)
        movq    40(%rcx),%rax
        movq    48(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r10
        movq    %rdx,%r11
        cmovgq  %rdx,%r10
        cmovgq  %rax,%r11
        movq    %r10,40(%rcx)
        movq    %r11,48(%rcx)
        movq    48(%rcx),%rax
        movq    56(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r10
        movq    %rdx,%r11
        cmovgq  %rdx,%r10
        cmovgq  %rax,%r11
        movq    %r10,48(%rcx)
        movq    %r11,56(%rcx)
        decq    %r12
        jne     .Lpass
        leaq    64(%rcx), %rcx
        cmpq    %r8, %rcx
        jb      .Lblock
.Ldone:
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
