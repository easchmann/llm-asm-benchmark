    .text
    .globl heat3d
    .type heat3d, @function

.macro BODY mv, sb, ad, ml, r0, r1, r2, r3, rc, rt
    \mv (%rbx), \r0
    \ml \rt, \r0, \r2
    \mv (%rbx,%r12), \r1
    \sb \r2, \r1, \r1
    \ad (%rbx,%r15), \r1, \r1
    \ml \rc, \r1, \r1
    \ad \r1, \r0, \r3
    \mv (%rbx,%r13), \r1
    \sb \r2, \r1, \r1
    \ad (%rbx,%rbp), \r1, \r1
    \ml \rc, \r1, \r1
    \ad \r1, \r3, \r3
    \mv 8(%rbx), \r1
    \sb \r2, \r1, \r1
    \ad -8(%rbx), \r1, \r1
    \ml \rc, \r1, \r1
    \ad \r1, \r3, \r3
    \mv \r3, (%r14)
.endm

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rdx, %r8
    movq %rcx, %r9
    leaq (%rdi,%rdi), %r10
    movq %rsi, %r13
    shlq $3, %r13
    movq %r13, %r12
    imulq %rsi, %r12
    movq %r13, %rbp
    negq %rbp
    movq %r12, %r15
    negq %r15
    movabsq $0x3FC0000000000000, %rax
    vmovq %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14
    movabsq $0x4000000000000000, %rax
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
.Lsweep:
    movq %r8, %r11
    addq %r12, %r11
    addq %r13, %r11
    movq %r9, %rdi
    addq %r12, %rdi
    addq %r13, %rdi
    leaq -2(%rsi), %rdx
.Liloop:
    leaq -2(%rsi), %rax
.Ljloop:
    leaq 8(%r11), %rbx
    leaq 8(%rdi), %r14
    leaq -2(%rsi), %rcx
.Lvloop:
    cmpq $4, %rcx
    jl .Ltail
    BODY vmovupd, vsubpd, vaddpd, vmulpd, %ymm0, %ymm1, %ymm2, %ymm3, %ymm14, %ymm15
    addq $32, %rbx
    addq $32, %r14
    subq $4, %rcx
    jmp .Lvloop
.Ltail:
    testq %rcx, %rcx
    jz .Lrowdone
    BODY vmovsd, vsubsd, vaddsd, vmulsd, %xmm0, %xmm1, %xmm2, %xmm3, %xmm14, %xmm15
    addq $8, %rbx
    addq $8, %r14
    decq %rcx
    jmp .Ltail
.Lrowdone:
    addq %r13, %r11
    addq %r13, %rdi
    decq %rax
    jnz .Ljloop
    addq %r13, %r11
    addq %r13, %r11
    addq %r13, %rdi
    addq %r13, %rdi
    decq %rdx
    jnz .Liloop
    xchgq %r8, %r9
    decq %r10
    jnz .Lsweep
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
