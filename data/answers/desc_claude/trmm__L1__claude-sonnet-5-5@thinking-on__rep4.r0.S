    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    movq %rdi, %r12
    shlq $3, %r12              # A row stride in bytes
    movq %rsi, %r13
    shlq $3, %r13              # B row stride in bytes
    leaq (%rdx,%r12), %r14     # &A[1][0]
    vbroadcastsd %xmm0, %ymm1
    xorq %r8, %r8              # i
.Liloop:
    cmpq %rdi, %r8
    jge .Ldone
    movq %rdi, %rbx
    subq %r8, %rbx
    decq %rbx                  # number of k iterations
    xorq %r9, %r9              # j
.Lvec:
    leaq 4(%r9), %rax
    cmpq %rsi, %rax
    jg .Ltail
    vmovupd (%rcx,%r9,8), %ymm2
    movq %r14, %r11
    leaq (%rcx,%r9,8), %rax
    addq %r13, %rax
    movq %rbx, %r10
    testq %r10, %r10
    jz .Lvdone
.Lvk:
    vbroadcastsd (%r11), %ymm3
    vmulpd (%rax), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq %r12, %r11
    addq %r13, %rax
    decq %r10
    jnz .Lvk
.Lvdone:
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%r9,8)
    addq $4, %r9
    jmp .Lvec
.Ltail:
    cmpq %rsi, %r9
    jge .Lnexti
    vmovsd (%rcx,%r9,8), %xmm2
    movq %r14, %r11
    leaq (%rcx,%r9,8), %rax
    addq %r13, %rax
    movq %rbx, %r10
    testq %r10, %r10
    jz .Ltdone
.Ltk:
    vmovsd (%r11), %xmm3
    vmulsd (%rax), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    addq %r12, %r11
    addq %r13, %rax
    decq %r10
    jnz .Ltk
.Ltdone:
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx,%r9,8)
    incq %r9
    jmp .Ltail
.Lnexti:
    addq %r13, %rcx
    addq %r12, %r14
    addq $8, %r14
    incq %r8
    jmp .Liloop
.Ldone:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
