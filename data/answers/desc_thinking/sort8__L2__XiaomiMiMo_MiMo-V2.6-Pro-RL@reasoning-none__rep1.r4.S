        .text
        .globl  sort8
        .type   sort8, @function

sort8:
        testq   %rdi, %rdi
        jle     .Ldone

        pushq   %r12
        movq    %rsi, %r12           /* a */
        leaq    (%r12,%rdi,8), %rsi  /* end = a + 8*n */
.Lblock:
        /* 6 passes, in rdi */
        movq    $6, %rdi
        movq    %r12, %rcx
.Lpass:
        /* compare-exchange (p, p+1) for p = rcx..rcx+40 step 8 */
        movq    0(%rcx),%rax
        movq    8(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,0(%rcx)
        movq    %r9,8(%rcx)

        movq    8(%rcx),%rax
        movq    16(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,8(%rcx)
        movq    %r9,16(%rcx)

        movq    16(%rcx),%rax
        movq    24(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,16(%rcx)
        movq    %r9,24(%rcx)

        movq    24(%rcx),%rax
        movq    32(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,24(%rcx)
        movq    %r9,32(%rcx)

        movq    32(%rcx),%rax
        movq    40(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,32(%rcx)
        movq    %r9,40(%rcx)

        movq    40(%rcx),%rax
        movq    48(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,40(%rcx)
        movq    %r9,48(%rcx)

        movq    48(%rcx),%rax
        movq    56(%rcx),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,48(%rcx)
        movq    %r9,56(%rcx)

        decq    %rdi
        jne     .Lpass

        leaq    64(%r12), %r12
        cmpq    %rsi, %r12
        jb      .Lblock

        popq    %r12
.Ldone:
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
