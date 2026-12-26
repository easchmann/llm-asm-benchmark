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

    movq %rdx, %r8              # src = A
    movq %rcx, %r9              # dst = B
    leaq (%rdi,%rdi), %rdi      # number of passes = 2*tsteps
    movq %rsi, %r10
    shlq $3, %r10               # row stride in bytes
    movq %r10, %r11
    imulq %rsi, %r11            # plane stride in bytes
    movq %r10, %rbx
    negq %rbx                   # -row stride
    movq %r11, %rbp
    negq %rbp                   # -plane stride

    movabsq $0x3FC0000000000000, %rax
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15 # 0.125
    movabsq $0x4000000000000000, %rax
    vmovq %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14 # 2.0

.Lpass:
    testq %rdi, %rdi
    jz .Ldone
    leaq 8(%r8,%r11), %r12
    addq %r10, %r12
    leaq 8(%r9,%r11), %r13
    addq %r10, %r13
    leaq -2(%rsi), %r14
.Li:
    leaq -2(%rsi), %r15
.Lj:
    movq %r12, %rdx
    movq %r13, %rcx
    leaq -2(%rsi), %rax
.Lk4:
    cmpq $4, %rax
    jl .Lks
    vmovupd (%rdx), %ymm0
    vmulpd %ymm0, %ymm14, %ymm1
    vmovupd (%rdx,%r11), %ymm2
    vsubpd %ymm1, %ymm2, %ymm2
    vaddpd (%rdx,%rbp), %ymm2, %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vmovupd (%rdx,%r10), %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vaddpd (%rdx,%rbx), %ymm3, %ymm3
    vmulpd %ymm15, %ymm3, %ymm3
    vmovupd 8(%rdx), %ymm4
    vsubpd %ymm1, %ymm4, %ymm4
    vaddpd -8(%rdx), %ymm4, %ymm4
    vmulpd %ymm15, %ymm4, %ymm4
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    addq $32, %rdx
    addq $32, %rcx
    subq $4, %rax
    jmp .Lk4
.Lks:
    testq %rax, %rax
    jz .Lkd
    vmovsd (%rdx), %xmm0
    vmulsd %xmm0, %xmm14, %xmm1
    vmovsd (%rdx,%r11), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%rdx,%rbp), %xmm2, %xmm2
    vmulsd %xmm15, %xmm2, %xmm2
    vmovsd (%rdx,%r10), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vaddsd (%rdx,%rbx), %xmm3, %xmm3
    vmulsd %xmm15, %xmm3, %xmm3
    vmovsd 8(%rdx), %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vaddsd -8(%rdx), %xmm4, %xmm4
    vmulsd %xmm15, %xmm4, %xmm4
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    addq $8, %rdx
    addq $8, %rcx
    decq %rax
    jmp .Lks
.Lkd:
    addq %r10, %r12
    addq %r10, %r13
    decq %r15
    jnz .Lj
    leaq (%r12,%r10,2), %r12
    leaq (%r13,%r10,2), %r13
    decq %r14
    jnz .Li
    xchgq %r8, %r9
    decq %rdi
    jmp .Lpass

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
