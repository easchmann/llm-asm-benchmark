.text
.globl mm2
.type mm2, @function

mm2:
    push rbp
    push r15
    push r14
    push r13
    push r12
    push rbx
    push r10

    # RSP = entry_RSP - 56
    # B=[RSP+64], C=[RSP+72], D=[RSP+80]

    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl

    movsd %xmm0, 88(%rsp)
    movsd %xmm1, 96(%rsp)
    movq %r8, 104(%rsp)
    movq %r9, 112(%rsp)
    movq 64(%rsp), 120(%rsp)
    movq 72(%rsp), 128(%rsp)
    movq 80(%rsp), 136(%rsp)

    movq 112(%rsp), %r11     # A
    movq 120(%rsp), %rbx     # B
    movq 128(%rsp), %r10     # C
    movq 136(%rsp), %r9      # D
    movq 104(%rsp), %r8      # tmp
    movsd 88(%rsp), %xmm2    # alpha
    movsd 96(%rsp), %xmm3    # beta

    # Phase 1: tmp = A*B
    xorq %rcx, %rcx
.L1i:
    movq %rcx, %rax
    mulq %r13, %rax
    salq %rax, 3
    leaq (%r8,%rax), %rax    # &tmp[i][0]
    movq %r13, %rdx
    movsd $0.0, (%rax)
    leaq 8(%rax), %rax
.L1z:
    leaq 8(%rax), %rax
    decq %rdx
    jnz .L1z

    movq %rcx, %rax
    mulq %r13, %rax
    salq %rax, 3
    leaq (%r8,%rax), %rax    # &tmp[i][0]

    xorq %rdx, %rdx
.L1k:
    movq %rcx, %rbp
    mulq %r14, %rbp
    addq %rdx, %rbp
    movsd (%r11,%rbp,8), %xmm5

    movq %rdx, %rbp
    mulq %r13, %rbp
    salq %rbp, 3
    leaq (%rbx,%rbp), %rbp

    xorq %r10, %r10
.L1j:
    movsd (%rbp,%r10,8), %xmm6
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    movsd (%rax,%r10,8), %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm8, (%rax,%r10,8)
    incq %r10
    cmpq %r13, %r10
    jne .L1j
    incq %rdx
    cmpq %r14, %rdx
    jne .L1k
    incq %rcx
    cmpq %r12, %rcx
    jne .L1i

    # Phase 2: D = alpha*(tmp*C) + beta*D
    xorq %rcx, %rcx
.L2i:
    movq %rcx, %rax
    mulq %r13, %rax
    salq %rax, 3
    leaq (%r8,%rax), %rax    # &tmp[i][0]

    xorq %r10, %r10
.L2l:
    xorpd %xmm5, %xmm5
    xorq %rdx, %rdx
.L2j:
    movsd (%rax,%rdx,8), %xmm6
    movq %rdx, %rbp
    mulq %r15, %rbp
    addq %r10, %rbp
    movq 128(%rsp), %r11     # C ptr (temporarily clobber r11)
    movsd (%r11,%rbp,8), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    incq %rdx
    cmpq %r13, %rdx
    jne .L2j

    # D[i][l] = alpha*xmm5 + beta*D[i][l]
    movq %rcx, %rax
    mulq %r15, %rax
    addq %r10, %rax
    movsd (%r9,%rax,8), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm8, (%r9,%rax,8)

    incq %r10
    cmpq %r15, %r10
    jne .L2l
    incq %rcx
    cmpq %r12, %rcx
    jne .L2i

    pop r10
    pop rbx
    pop r12
    pop r13
    pop r14
    pop r15
    pop rbp
    ret
