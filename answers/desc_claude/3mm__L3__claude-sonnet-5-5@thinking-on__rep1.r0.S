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
    subq $160, %rsp
    # stage table: each stage 48 bytes: M,N,K,out,X,Y
    # stage 0: E = A*B
    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %r9, 24(%rsp)
    movq 216(%rsp), %rax
    movq %rax, 32(%rsp)
    movq 224(%rsp), %rax
    movq %rax, 40(%rsp)
    # stage 1: F = C*D
    movq %rsi, 48(%rsp)
    movq %rcx, 56(%rsp)
    movq %r8, 64(%rsp)
    movq 232(%rsp), %rax
    movq %rax, 72(%rsp)
    movq 240(%rsp), %rax
    movq %rax, 80(%rsp)
    movq 248(%rsp), %rax
    movq %rax, 88(%rsp)
    # stage 2: G = E*F
    movq %rdi, 96(%rsp)
    movq %rcx, 104(%rsp)
    movq %rsi, 112(%rsp)
    movq 256(%rsp), %rax
    movq %rax, 120(%rsp)
    movq %r9, 128(%rsp)
    movq 232(%rsp), %rax
    movq %rax, 136(%rsp)
    movq $0, 144(%rsp)

.Lstage:
    movq 144(%rsp), %rax
    imulq $48, %rax, %rax
    addq %rsp, %rax
    movq 0(%rax), %r10
    movq 8(%rax), %r11
    movq 16(%rax), %r12
    movq 24(%rax), %r13
    movq 32(%rax), %r14
    movq 40(%rax), %r15
    xorq %rbx, %rbx
.Li:
    movq %rbx, %rdi
    imulq %r11, %rdi
    leaq (%r13,%rdi,8), %rdi
    xorq %rax, %rax
.Lz:
    cmpq %r11, %rax
    jge .Lzd
    movq $0, (%rdi,%rax,8)
    incq %rax
    jmp .Lz
.Lzd:
    movq %rbx, %rsi
    imulq %r12, %rsi
    leaq (%r14,%rsi,8), %rsi
    xorq %rbp, %rbp
.Lk:
    vbroadcastsd (%rsi,%rbp,8), %ymm0
    movq %rbp, %rdx
    imulq %r11, %rdx
    leaq (%r15,%rdx,8), %rdx
    xorq %rax, %rax
.Lvec:
    leaq 4(%rax), %rcx
    cmpq %r11, %rcx
    jg .Ltail
    vmulpd (%rdx,%rax,8), %ymm0, %ymm1
    vaddpd (%rdi,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    movq %rcx, %rax
    jmp .Lvec
.Ltail:
    cmpq %r11, %rax
    jge .Ltd
    vmulsd (%rdx,%rax,8), %xmm0, %xmm1
    vaddsd (%rdi,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax,8)
    incq %rax
    jmp .Ltail
.Ltd:
    incq %rbp
    cmpq %r12, %rbp
    jl .Lk
    incq %rbx
    cmpq %r10, %rbx
    jl .Li

    incq 144(%rsp)
    cmpq $3, 144(%rsp)
    jl .Lstage

    vzeroupper
    addq $160, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
