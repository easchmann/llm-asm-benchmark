    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $24, %rsp
    # stack: 0 src, 8 dst, 16 counter
    leaq (%rdi,%rdi), %rax
    movq %rax, 16(%rsp)
    movq %rdx, 0(%rsp)       # src = A
    movq %rcx, 8(%rsp)       # dst = B
    leaq -1(%rsi), %rdi      # rdi = n-1
    leaq (,%rsi,8), %r8      # row stride
    movq %r8, %r9
    imulq %rsi, %r9          # plane stride
    movabsq $0x3FC0000000000000, %rax
    movq %rax, %xmm6         # 0.125
    movabsq $0x4000000000000000, %rax
    movq %rax, %xmm7         # 2.0
.Lpass:
    movq 0(%rsp), %r12
    movq 8(%rsp), %r13
    addq %r9, %r12
    addq %r9, %r13
    leaq -2(%rsi), %r10
.Li:
    movq %r12, %r14
    movq %r13, %r15
    addq %r8, %r14
    addq %r8, %r15
    leaq -2(%rsi), %r11
.Lj:
    leaq (%r14,%r9), %rbx
    movq %r14, %rbp
    subq %r9, %rbp
    leaq (%r14,%r8), %rdx
    movq %r14, %rcx
    subq %r8, %rcx
    movl $1, %eax
.Lk:
    movsd (%r14,%rax,8), %xmm0
    movapd %xmm0, %xmm1
    mulsd %xmm7, %xmm1
    movsd (%rbx,%rax,8), %xmm2
    subsd %xmm1, %xmm2
    addsd (%rbp,%rax,8), %xmm2
    mulsd %xmm6, %xmm2
    movsd (%rdx,%rax,8), %xmm3
    subsd %xmm1, %xmm3
    addsd (%rcx,%rax,8), %xmm3
    mulsd %xmm6, %xmm3
    movsd 8(%r14,%rax,8), %xmm4
    subsd %xmm1, %xmm4
    addsd -8(%r14,%rax,8), %xmm4
    mulsd %xmm6, %xmm4
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    movsd %xmm0, (%r15,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jb .Lk
    addq %r8, %r14
    addq %r8, %r15
    decq %r11
    jnz .Lj
    addq %r9, %r12
    addq %r9, %r13
    decq %r10
    jnz .Li
    # swap src/dst
    movq 0(%rsp), %rax
    movq 8(%rsp), %rcx
    movq %rcx, 0(%rsp)
    movq %rax, 8(%rsp)
    decq 16(%rsp)
    jnz .Lpass
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
