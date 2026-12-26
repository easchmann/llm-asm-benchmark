    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    movq    40(%rsp), %r10          # w
    movq    48(%rsp), %r11          # x
    movq    56(%rsp), %rax          # y
    movq    64(%rsp), %rbx          # z

    # Loop 1: A += u1*v1 + u2*v2
    xorl    %r12d, %r12d
    movq    %rsi, %r14
1:
    cmpq    %rdi, %r12
    jge     4f
    movsd   (%rdx,%r12,8), %xmm2
    movsd   (%r8,%r12,8), %xmm3
    xorl    %r13d, %r13d
2:
    cmpq    %rdi, %r13
    jge     3f
    movsd   (%rcx,%r13,8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r9,%r13,8), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   (%r14,%r13,8), %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r14,%r13,8)
    incq    %r13
    jmp     2b
3:
    leaq    (%r14,%rdi,8), %r14
    incq    %r12
    jmp     1b
4:
    # Loop 2: x[j] += beta*A[i][j]*y[i]
    xorl    %r12d, %r12d
    movq    %rsi, %r14
5:
    cmpq    %rdi, %r12
    jge     8f
    movsd   (%rax,%r12,8), %xmm2
    xorl    %r13d, %r13d
6:
    cmpq    %rdi, %r13
    jge     7f
    movsd   (%r14,%r13,8), %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   (%r11,%r13,8), %xmm4
    movsd   %xmm4, (%r11,%r13,8)
    incq    %r13
    jmp     6b
7:
    leaq    (%r14,%rdi,8), %r14
    incq    %r12
    jmp     5b
8:
    # x += z
    xorl    %r12d, %r12d
9:
    cmpq    %rdi, %r12
    jge     10f
    movsd   (%r11,%r12,8), %xmm4
    addsd   (%rbx,%r12,8), %xmm4
    movsd   %xmm4, (%r11,%r12,8)
    incq    %r12
    jmp     9b
10:
    # Loop 3: w[i] += alpha*A[i][j]*x[j]
    xorl    %r12d, %r12d
    movq    %rsi, %r14
11:
    cmpq    %rdi, %r12
    jge     14f
    movsd   (%r10,%r12,8), %xmm2
    xorl    %r13d, %r13d
12:
    cmpq    %rdi, %r13
    jge     13f
    movsd   (%r14,%r13,8), %xmm4
    mulsd   %xmm0, %xmm4
    mulsd   (%r11,%r13,8), %xmm4
    addsd   %xmm4, %xmm2
    incq    %r13
    jmp     12b
13:
    movsd   %xmm2, (%r10,%r12,8)
    leaq    (%r14,%rdi,8), %r14
    incq    %r12
    jmp     11b
14:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
