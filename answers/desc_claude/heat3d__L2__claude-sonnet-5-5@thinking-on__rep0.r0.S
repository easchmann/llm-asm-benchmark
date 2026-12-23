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

    movq %rdx, %r8              # src
    movq %rcx, %r9              # dst
    leaq (%rdi,%rdi), %rdi      # total passes = 2*tsteps
    movq %rsi, %r11
    imulq %rsi, %r11
    shlq $3, %r11               # plane stride in bytes

    movabsq $0x4000000000000000, %rax
    vmovq %rax, %xmm7
    vbroadcastsd %xmm7, %ymm7   # 2.0
    movabsq $0x3FC0000000000000, %rax
    vmovq %rax, %xmm6
    vbroadcastsd %xmm6, %ymm6   # 0.125

.Lpass:
    movq $1, %rdx               # i
    movq %r8, %r12
    addq %r11, %r12
    leaq (%r12,%rsi,8), %r12
    movq %r9, %r13
    addq %r11, %r13
    leaq (%r13,%rsi,8), %r13
.Liloop:
    movq $1, %rcx               # j
.Ljloop:
    movq %rsi, %r10
    shlq $3, %r10
    leaq (%r12,%r10), %rbx
    movq %r12, %rbp
    subq %r10, %rbp
    leaq (%r12,%r11), %r14
    movq %r12, %r15
    subq %r11, %r15
    movq $1, %rax
.Lvec:
    leaq 4(%rax), %r10
    cmpq %rsi, %r10
    jge .Lscalar
    vmovupd (%r12,%rax,8), %ymm0
    vmulpd %ymm7, %ymm0, %ymm1
    vmovupd (%r14,%rax,8), %ymm2
    vsubpd %ymm1, %ymm2, %ymm2
    vaddpd (%r15,%rax,8), %ymm2, %ymm2
    vmovupd (%rbx,%rax,8), %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vaddpd (%rbp,%rax,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd 8(%r12,%rax,8), %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vaddpd -8(%r12,%rax,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmulpd %ymm6, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lvec
.Lscalar:
    leaq 1(%rax), %r10
    cmpq %rsi, %r10
    jge .Lrowdone
    vmovsd (%r12,%rax,8), %xmm0
    vmulsd %xmm7, %xmm0, %xmm1
    vmovsd (%r14,%rax,8), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%r15,%rax,8), %xmm2, %xmm2
    vmovsd (%rbx,%rax,8), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vaddsd (%rbp,%rax,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd 8(%r12,%rax,8), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vaddsd -8(%r12,%rax,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm6, %xmm2, %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rax,8)
    incq %rax
    jmp .Lscalar
.Lrowdone:
    leaq (%r12,%rsi,8), %r12
    leaq (%r13,%rsi,8), %r13
    incq %rcx
    leaq 1(%rcx), %r10
    cmpq %rsi, %r10
    jl .Ljloop
    leaq (%r12,%rsi,8), %r12
    leaq (%r12,%rsi,8), %r12
    leaq (%r13,%rsi,8), %r13
    leaq (%r13,%rsi,8), %r13
    incq %rdx
    leaq 1(%rdx), %r10
    cmpq %rsi, %r10
    jl .Liloop

    xchgq %r8, %r9
    decq %rdi
    jnz .Lpass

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
