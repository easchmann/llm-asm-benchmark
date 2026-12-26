    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq 56(%rsp), %r10        # B
    movq 64(%rsp), %r11        # C
    movq 72(%rsp), %rbx        # D

    # Phase 1: tmp = alpha * A * B
    leaq 0(,%rsi,8), %r15      # stride of B rows
    xorq %r12, %r12
.L1i:
    xorq %r13, %r13
.L1j:
    xorpd %xmm2, %xmm2
    movq %r12, %rax
    imulq %rdx, %rax
    leaq (%r9,%rax,8), %rax    # A row ptr
    leaq (%r10,%r13,8), %rbp   # B col ptr
    movq %rdx, %r14
.L1k:
    movsd (%rax), %xmm3
    mulsd (%rbp), %xmm3
    addsd %xmm3, %xmm2
    addq $8, %rax
    addq %r15, %rbp
    decq %r14
    jnz .L1k
    mulsd %xmm0, %xmm2
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r13, %rax
    movsd %xmm2, (%r8,%rax,8)
    incq %r13
    cmpq %rsi, %r13
    jl .L1j
    incq %r12
    cmpq %rdi, %r12
    jl .L1i

    # Phase 2: D = tmp*C + beta*D
    leaq 0(,%rcx,8), %r15      # stride of C rows
    xorq %r12, %r12
.L2i:
    xorq %r13, %r13
.L2l:
    movq %r12, %rax
    imulq %rcx, %rax
    addq %r13, %rax
    leaq (%rbx,%rax,8), %rax   # &D[i][l]
    movsd (%rax), %xmm2
    mulsd %xmm1, %xmm2
    pushq %rax                 # save D ptr
    movq %r12, %rax
    imulq %rsi, %rax
    leaq (%r8,%rax,8), %rax    # tmp row ptr
    leaq (%r11,%r13,8), %rbp   # C col ptr
    movq %rsi, %r14
.L2j:
    movsd (%rax), %xmm3
    mulsd (%rbp), %xmm3
    addsd %xmm3, %xmm2
    addq $8, %rax
    addq %r15, %rbp
    decq %r14
    jnz .L2j
    popq %rax
    movsd %xmm2, (%rax)
    incq %r13
    cmpq %rcx, %r13
    jl .L2l
    incq %r12
    cmpq %rdi, %r12
    jl .L2i

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
