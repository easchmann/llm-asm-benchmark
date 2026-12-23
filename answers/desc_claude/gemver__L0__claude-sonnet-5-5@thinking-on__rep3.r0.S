        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        movq    32(%rsp), %r10          # w
        movq    40(%rsp), %r11          # x
        movq    48(%rsp), %rax          # y
        # ---- loop 1: A update ----
        movq    %rsi, %r13              # row pointer
        xorl    %ebx, %ebx              # i
1:
        movsd   (%rdx,%rbx,8), %xmm2    # u1[i]
        movsd   (%r8,%rbx,8), %xmm3     # u2[i]
        xorl    %r12d, %r12d            # j
2:
        movsd   (%rcx,%r12,8), %xmm4
        mulsd   %xmm2, %xmm4
        movsd   (%r13,%r12,8), %xmm5
        addsd   %xmm4, %xmm5
        movsd   (%r9,%r12,8), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   %xmm4, %xmm5
        movsd   %xmm5, (%r13,%r12,8)
        incq    %r12
        cmpq    %rdi, %r12
        jl      2b
        leaq    (%r13,%rdi,8), %r13
        incq    %rbx
        cmpq    %rdi, %rbx
        jl      1b
        # ---- loop 2+3: x ----
        movq    56(%rsp), %rcx          # z
        leaq    (,%rdi,8), %rdx         # row stride in bytes
        xorl    %ebx, %ebx              # i
3:
        movsd   (%r11,%rbx,8), %xmm4
        leaq    (%rsi,%rbx,8), %r13     # &A[0*n+i]
        xorl    %r12d, %r12d
4:
        movsd   (%r13), %xmm5
        mulsd   %xmm1, %xmm5
        mulsd   (%rax,%r12,8), %xmm5
        addsd   %xmm5, %xmm4
        addq    %rdx, %r13
        incq    %r12
        cmpq    %rdi, %r12
        jl      4b
        addsd   (%rcx,%rbx,8), %xmm4
        movsd   %xmm4, (%r11,%rbx,8)
        incq    %rbx
        cmpq    %rdi, %rbx
        jl      3b
        # ---- loop 4: w ----
        movq    %rsi, %r13
        xorl    %ebx, %ebx
5:
        movsd   (%r10,%rbx,8), %xmm4
        xorl    %r12d, %r12d
6:
        movsd   (%r13,%r12,8), %xmm5
        mulsd   %xmm0, %xmm5
        mulsd   (%r11,%r12,8), %xmm5
        addsd   %xmm5, %xmm4
        incq    %r12
        cmpq    %rdi, %r12
        jl      6b
        movsd   %xmm4, (%r10,%rbx,8)
        addq    %rdx, %r13
        incq    %rbx
        cmpq    %rdi, %rbx
        jl      5b
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
