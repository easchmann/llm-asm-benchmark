        .text
        .globl  sort8
        .type   sort8, @function

sort8:
        testq   %rdi, %rdi
        jle     .Ldone

        pushq   %r12
        pushq   %r13
        movq    %rsi, %r12              /* ptr */
        leaq    (%rsi,%rdi,8), %r13     /* end = a + n*8 */

.Lblock:
        movq    $7, %rdi                /* 7 bubble passes */

.Lpass:
        /* CE(0,1) */
        movq    0(%r12),%rax
        movq    8(%r12),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,0(%r12)
        movq    %r9,8(%r12)

        /* CE(1,2) */
        movq    8(%r12),%rax
        movq    16(%r12),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,8(%r12)
        movq    %r9,16(%r12)

        /* CE(2,3) */
        movq    16(%r12),%rax
        movq    24(%r12),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,16(%r12)
        movq    %r9,24(%r12)

        /* CE(3,4) */
        movq    24(%r12),%rax
        movq    32(%r12),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,24(%r12)
        movq    %r9,32(%r12)

        /* CE(4,5) */
        movq    32(%r12),%rax
        movq    40(%r12),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,32(%r12)
        movq    %r9,40(%r12)

        /* CE(5,6) */
        movq    40(%r12),%rax
        movq    48(%r12),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,40(%r12)
        movq    %r9,48(%r12)

        /* CE(6,7) */
        movq    48(%r12),%rax
        movq    56(%r12),%rdx
        cmpq    %rdx,%rax
        movq    %rax,%r8
        movq    %rdx,%r9
        cmovgq  %rdx,%r8
        cmovgq  %rax,%r9
        movq    %r8,48(%r12)
        movq    %r9,56(%r12)

        decq    %rdi
        jne     .Lpass

        leaq    64(%r12), %r12
        cmpq    %r13, %r12
        jb      .Lblock

        popq    %r13
        popq    %r12
.Ldone:
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
