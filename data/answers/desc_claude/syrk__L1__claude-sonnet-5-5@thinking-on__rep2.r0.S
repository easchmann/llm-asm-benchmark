    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq %rbx
    pushq %r12
    movq %rdx, %rbx            # C row pointer
    movq %rsi, %r12
    shlq $3, %r12              # row stride of A in bytes
    movq %rcx, %r10            # A row i pointer
    xorl %r8d, %r8d            # i = 0
.Li:
    cmpq %rdi, %r8
    jge .Ldone
    movq %rcx, %r11            # A row j pointer
    xorl %r9d, %r9d            # j = 0
.Lj:
    cmpq %r8, %r9
    jg .Lnexti
    vxorpd %ymm2, %ymm2, %ymm2
    xorl %eax, %eax
    movq %rsi, %rdx
    andq $-4, %rdx
.Lv:
    cmpq %rdx, %rax
    jge .Lvend
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd (%r11,%rax,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rax
    jmp .Lv
.Lvend:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
.Lt:
    cmpq %rsi, %rax
    jge .Ltdone
    vmovsd (%r10,%rax,8), %xmm3
    vmulsd (%r11,%rax,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %rax
    jmp .Lt
.Ltdone:
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%rbx,%r9,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rbx,%r9,8)
    addq %r12, %r11
    incq %r9
    jmp .Lj
.Lnexti:
    addq %r12, %r10
    leaq (%rbx,%rdi,8), %rbx
    incq %r8
    jmp .Li
.Ldone:
    vzeroupper
    popq %r12
    popq %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
