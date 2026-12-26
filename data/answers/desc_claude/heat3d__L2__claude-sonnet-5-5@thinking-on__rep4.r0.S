    .text
    .globl heat3d
    .type heat3d,@function

.macro STEP S, D
    mov $1, %r10
1:  # i loop
    mov $1, %r11
2:  # j loop
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    imul %rsi, %rax
    inc %rax
    shl $3, %rax
    lea (\S,%rax), %r12
    lea (\D,%rax), %r13
    lea (%r12), %rax
    mov %r12, %rbx
    sub %r8, %rbx
    lea (%r12,%r8), %rbp
    mov %r12, %rdi
    sub %r9, %rdi
    lea (%r12,%r9), %rax
    xor %r15, %r15
    cmp %r14, %r15
    jge 4f
3:  # vector loop
    vmovupd (%r12,%r15,8), %ymm0
    vmovupd -8(%r12,%r15,8), %ymm1
    vaddpd 8(%r12,%r15,8), %ymm1, %ymm1
    vaddpd (%rbx,%r15,8), %ymm1, %ymm1
    vaddpd (%rbp,%r15,8), %ymm1, %ymm1
    vaddpd (%rdi,%r15,8), %ymm1, %ymm1
    vaddpd (%rax,%r15,8), %ymm1, %ymm1
    vmulpd %ymm15, %ymm0, %ymm2
    vsubpd %ymm2, %ymm1, %ymm1
    vmulpd %ymm14, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%r15,8)
    add $4, %r15
    cmp %r14, %r15
    jl 3b
4:  # scalar tail
    cmp 8(%rsp), %r15
    jge 6f
5:
    vmovsd (%r12,%r15,8), %xmm0
    vmovsd -8(%r12,%r15,8), %xmm1
    vaddsd 8(%r12,%r15,8), %xmm1, %xmm1
    vaddsd (%rbx,%r15,8), %xmm1, %xmm1
    vaddsd (%rbp,%r15,8), %xmm1, %xmm1
    vaddsd (%rdi,%r15,8), %xmm1, %xmm1
    vaddsd (%rax,%r15,8), %xmm1, %xmm1
    vmulsd %xmm15, %xmm0, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm14, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%r15,8)
    inc %r15
    cmp 8(%rsp), %r15
    jl 5b
6:
    inc %r11
    cmp 16(%rsp), %r11
    jl 2b
    inc %r10
    cmp 16(%rsp), %r10
    jl 1b
.endm

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $24, %rsp
    mov %rdi, (%rsp)
    lea -2(%rsi), %rax
    mov %rax, 8(%rsp)
    lea -3(%rax), %r14
    lea -1(%rsi), %rax
    mov %rax, 16(%rsp)
    mov %rsi, %r8
    shl $3, %r8
    mov %rsi, %r9
    imul %rsi, %r9
    shl $3, %r9
    mov $0x3FC0000000000000, %rax
    vmovq %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14
    mov $0x4018000000000000, %rax
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
7:
    STEP %rdx, %rcx
    STEP %rcx, %rdx
    decq (%rsp)
    jg 7b
    vzeroupper
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size heat3d,.-heat3d
    .section .note.GNU-stack,"",@progbits
