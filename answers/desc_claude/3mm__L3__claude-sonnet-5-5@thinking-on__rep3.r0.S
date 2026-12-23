    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp
    # locals: 0 ni, 8 nj, 16 nk, 24 nl, 32 nm, 40 E
    # stack args: A 120, B 128, F 136, C 144, D 152, G 160
    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rcx, 24(%rsp)
    movq %r8, 32(%rsp)
    movq %r9, 40(%rsp)
    xorq %r15, %r15
.Lpass:
    cmpq $0, %r15
    je .Lp0
    cmpq $1, %r15
    je .Lp1
    # pass 2: G = E * F  (n=ni, m=nl, p=nj)
    movq 0(%rsp), %r10
    movq 24(%rsp), %r11
    movq 8(%rsp), %rbx
    movq 160(%rsp), %r12
    movq 40(%rsp), %r13
    movq 136(%rsp), %r14
    jmp .Lgo
.Lp0:
    # E = A * B (n=ni, m=nj, p=nk)
    movq 0(%rsp), %r10
    movq 8(%rsp), %r11
    movq 16(%rsp), %rbx
    movq 40(%rsp), %r12
    movq 120(%rsp), %r13
    movq 128(%rsp), %r14
    jmp .Lgo
.Lp1:
    # F = C * D (n=nj, m=nl, p=nm)
    movq 8(%rsp), %r10
    movq 24(%rsp), %r11
    movq 32(%rsp), %rbx
    movq 136(%rsp), %r12
    movq 144(%rsp), %r13
    movq 152(%rsp), %r14
.Lgo:
    xorq %rax, %rax
.Liloop:
    cmpq %r10, %rax
    jge .Lidone
    xorq %rcx, %rcx
.Ljloop:
    cmpq %r11, %rcx
    jge .Ljdone
    xorpd %xmm0, %xmm0
    movq %rax, %rsi
    imulq %rbx, %rsi
    leaq (%r13,%rsi,8), %rsi
    leaq (%r14,%rcx,8), %rdi
    movq %rbx, %rdx
.Lkloop:
    testq %rdx, %rdx
    jz .Lkdone
    movsd (%rsi), %xmm1
    mulsd (%rdi), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    leaq (%rdi,%r11,8), %rdi
    decq %rdx
    jmp .Lkloop
.Lkdone:
    movq %rax, %r8
    imulq %r11, %r8
    addq %rcx, %r8
    movsd %xmm0, (%r12,%r8,8)
    incq %rcx
    jmp .Ljloop
.Ljdone:
    incq %rax
    jmp .Liloop
.Lidone:
    incq %r15
    cmpq $3, %r15
    jl .Lpass
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
