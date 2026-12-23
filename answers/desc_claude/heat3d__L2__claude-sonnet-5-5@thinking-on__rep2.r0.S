    .text
    .globl heat3d
    .type heat3d,@function
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rax
    addq %rax, %rax
    movq %rax, %rdi            # total steps = 2*tsteps
    movq %rsi, %r8
    shlq $3, %r8               # row stride bytes
    movq %rsi, %r9
    imulq %rsi, %r9
    shlq $3, %r9               # plane stride bytes
    movq %r8, %r13
    negq %r13
    movq %r9, %r14
    negq %r14

    movq $0x4000000000000000, %rax
    vmovq %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14
    movq $0x3FC0000000000000, %rax
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

.Lstep:
    movq %rsi, %r10
    subq $2, %r10              # i count
    leaq (%rdx,%r9), %rbx
    addq %r8, %rbx
    leaq (%rcx,%r9), %rbp
    addq %r8, %rbp
.Liloop:
    movq %rsi, %r11
    subq $2, %r11              # j count
.Ljloop:
    movl $1, %r12d
    leaq -1(%rsi), %r15        # n-1
.Lvloop:
    leaq 4(%r12), %rax
    cmpq %r15, %rax
    jg .Ltail
    leaq (%rbx,%r12,8), %rax
    vmovupd (%rax), %ymm0
    vaddpd %ymm0, %ymm0, %ymm1
    vmovupd (%rax,%r9), %ymm2
    vsubpd %ymm1, %ymm2, %ymm2
    vaddpd (%rax,%r14), %ymm2, %ymm2
    vmovupd (%rax,%r8), %ymm3
    vsubpd %ymm1, %ymm3, %ymm3
    vaddpd (%rax,%r13), %ymm3, %ymm3
    vmovupd 8(%rax), %ymm4
    vsubpd %ymm1, %ymm4, %ymm4
    vaddpd -8(%rax), %ymm4, %ymm4
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%r12,8)
    addq $4, %r12
    jmp .Lvloop
.Ltail:
    cmpq %r15, %r12
    jge .Ljdone
    leaq (%rbx,%r12,8), %rax
    vmovsd (%rax), %xmm0
    vaddsd %xmm0, %xmm0, %xmm1
    vmovsd (%rax,%r9), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%rax,%r14), %xmm2, %xmm2
    vmovsd (%rax,%r8), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vaddsd (%rax,%r13), %xmm3, %xmm3
    vmovsd 8(%rax), %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vaddsd -8(%rax), %xmm4, %xmm4
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2
    vmulsd %xmm15, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rbp,%r12,8)
    incq %r12
    jmp .Ltail
.Ljdone:
    addq %r8, %rbx
    addq %r8, %rbp
    decq %r11
    jnz .Ljloop
    leaq (%rbx,%r8,2), %rbx
    leaq (%rbp,%r8,2), %rbp
    # rows advanced: after last j row we are at row n-1; need row 1 of next plane = +2 rows
    # (rbx currently at row n-1 after the final increment, so +2 rows is correct)
    decq %r10
    jnz .Liloop

    movq %rdx, %rax
    movq %rcx, %rdx
    movq %rax, %rcx
    decq %rdi
    jnz .Lstep

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size heat3d,.-heat3d
    .section .note.GNU-stack,"",@progbits
