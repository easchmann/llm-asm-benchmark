    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    movq 40(%rsp), %r10        # w
    movq 48(%rsp), %r11        # x
    movq 56(%rsp), %rbx        # y
    movq 64(%rsp), %rbp        # z
    movq %rsi, %r13            # A base

    # Loop 1: A update
    xorl %r12d, %r12d
.L1i:
    movsd (%rdx,%r12,8), %xmm2
    movsd (%r8,%r12,8), %xmm3
    xorl %eax, %eax
.L1j:
    movsd (%rsi,%rax,8), %xmm4
    movsd (%rcx,%rax,8), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd (%r9,%rax,8), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rsi,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jb .L1j
    leaq (%rsi,%rdi,8), %rsi
    incq %r12
    cmpq %rdi, %r12
    jb .L1i

    # Loop 2: x update (with z)
    movq %rdi, %r12
    shlq $3, %r12              # row stride in bytes
    xorl %eax, %eax
.L2i:
    xorpd %xmm3, %xmm3
    leaq (%r13,%rax,8), %rdx
    xorl %ecx, %ecx
.L2j:
    movsd (%rdx), %xmm4
    mulsd (%rbx,%rcx,8), %xmm4
    addsd %xmm4, %xmm3
    addq %r12, %rdx
    incq %rcx
    cmpq %rdi, %rcx
    jb .L2j
    mulsd %xmm1, %xmm3
    addsd (%r11,%rax,8), %xmm3
    addsd (%rbp,%rax,8), %xmm3
    movsd %xmm3, (%r11,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jb .L2i

    # Loop 3: w update
    movq %r13, %rsi
    xorl %eax, %eax
.L3i:
    xorpd %xmm3, %xmm3
    xorl %ecx, %ecx
.L3j:
    movsd (%rsi,%rcx,8), %xmm4
    mulsd (%r11,%rcx,8), %xmm4
    addsd %xmm4, %xmm3
    incq %rcx
    cmpq %rdi, %rcx
    jb .L3j
    mulsd %xmm0, %xmm3
    addsd (%r10,%rax,8), %xmm3
    movsd %xmm3, (%r10,%rax,8)
    addq %r12, %rsi
    incq %rax
    cmpq %rdi, %rax
    jb .L3i

    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
