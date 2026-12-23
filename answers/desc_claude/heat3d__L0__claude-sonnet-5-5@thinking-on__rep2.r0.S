    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi                 # tsteps counter at (%rsp)

    mov %rsi, %r8
    shl $3, %r8               # r8 = 8n (j stride)
    mov %r8, %r9
    imul %rsi, %r9            # r9 = 8n*n (i stride)
    lea -1(%rsi), %r10        # r10 = n-1
    lea -2(%rsi), %r11
    shl $3, %r11              # r11 = (n-2)*8
    mov $0x3FC0000000000000, %rax
    vmovq %rax, %xmm7         # 0.125

    .macro SWEEP src, dst
    mov $1, %r12
1:
    mov $1, %r13
2:
    mov %r12, %rax
    imul %r9, %rax
    mov %r13, %rbx
    imul %r8, %rbx
    add %rbx, %rax
    lea 8(\src,%rax), %r14
    lea 8(\dst,%rax), %r15
    lea (%r14,%r9), %rsi
    mov %r14, %rax
    sub %r9, %rax
    lea (%r14,%r8), %rdi
    mov %r14, %rbx
    sub %r8, %rbx
    xor %ebp, %ebp
3:
    vmovsd (%r14,%rbp), %xmm0
    vaddsd %xmm0, %xmm0, %xmm1
    vmovsd (%rsi,%rbp), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%rax,%rbp), %xmm2, %xmm2
    vmulsd %xmm7, %xmm2, %xmm2
    vmovsd (%rdi,%rbp), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vaddsd (%rbx,%rbp), %xmm3, %xmm3
    vmulsd %xmm7, %xmm3, %xmm3
    vmovsd 8(%r14,%rbp), %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vaddsd -8(%r14,%rbp), %xmm4, %xmm4
    vmulsd %xmm7, %xmm4, %xmm4
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r15,%rbp)
    add $8, %rbp
    cmp %r11, %rbp
    jb 3b
    inc %r13
    cmp %r10, %r13
    jb 2b
    inc %r12
    cmp %r10, %r12
    jb 1b
    .endm

.Ltloop:
    SWEEP %rdx, %rcx
    SWEEP %rcx, %rdx
    decq (%rsp)
    jnz .Ltloop

    vzeroupper
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
