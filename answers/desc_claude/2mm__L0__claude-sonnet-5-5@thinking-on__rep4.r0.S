    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r14
    pushq %r15
    # after 5 pushes: B at 48(%rsp), C at 56(%rsp), D at 64(%rsp)
    movq 48(%rsp), %r10
    movq 56(%rsp), %r11
    movq 64(%rsp), %rax
    movq %r8, %r15              # tmp base
    xorpd %xmm4, %xmm4
    xorq %r12, %r12
.L1i:
    xorl %ebx, %ebx
.L1z:
    movsd %xmm4, (%r8,%rbx,8)
    incq %rbx
    cmpq %rsi, %rbx
    jb .L1z
    xorl %ebx, %ebx
    movq %r10, %r14
.L1k:
    movsd (%r9,%rbx,8), %xmm2
    mulsd %xmm0, %xmm2
    xorl %ebp, %ebp
.L1j:
    movsd (%r14,%rbp,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd (%r8,%rbp,8), %xmm3
    movsd %xmm3, (%r8,%rbp,8)
    incq %rbp
    cmpq %rsi, %rbp
    jb .L1j
    leaq (%r14,%rsi,8), %r14
    incq %rbx
    cmpq %rdx, %rbx
    jb .L1k
    leaq (%r8,%rsi,8), %r8
    leaq (%r9,%rdx,8), %r9
    incq %r12
    cmpq %rdi, %r12
    jb .L1i

    # phase 2
    movq %r15, %r8
    xorq %r12, %r12
.L2i:
    xorl %ebx, %ebx
.L2s:
    movsd (%rax,%rbx,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%rax,%rbx,8)
    incq %rbx
    cmpq %rcx, %rbx
    jb .L2s
    xorl %ebx, %ebx
    movq %r11, %r14
.L2k:
    movsd (%r8,%rbx,8), %xmm2
    xorl %ebp, %ebp
.L2j:
    movsd (%r14,%rbp,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd (%rax,%rbp,8), %xmm3
    movsd %xmm3, (%rax,%rbp,8)
    incq %rbp
    cmpq %rcx, %rbp
    jb .L2j
    leaq (%r14,%rcx,8), %r14
    incq %rbx
    cmpq %rsi, %rbx
    jb .L2k
    leaq (%rax,%rcx,8), %rax
    leaq (%r8,%rsi,8), %r8
    incq %r12
    cmpq %rdi, %r12
    jb .L2i

    popq %r15
    popq %r14
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
