    .text
    .globl gemm
    .type gemm, @function
gemm:
    push %rbx
    push %r12
    push %r13
    mov %rsi, %r13
    shl $3, %r13                # bytes per row of C/B
    vbroadcastsd %xmm0, %ymm0   # alpha
    vbroadcastsd %xmm1, %ymm1   # beta
    mov %rdi, %r10              # i counter
.Li:
    # scale C row by beta
    xor %eax, %eax
.Lsv:
    lea 4(%rax), %rbx
    cmp %rsi, %rbx
    jg .Lst
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    add $4, %rax
    jmp .Lsv
.Lst:
    cmp %rsi, %rax
    jge .Lsd
    vmovsd (%rcx,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx,%rax,8)
    inc %rax
    jmp .Lst
.Lsd:
    mov %r9, %r12               # B row pointer
    mov %rdx, %r11              # k counter
.Lk:
    vmovsd (%r8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2  # alpha*A[i][k]
    vbroadcastsd %xmm2, %ymm3
    add $8, %r8
    xor %eax, %eax
.Ljv:
    lea 4(%rax), %rbx
    cmp %rsi, %rbx
    jg .Ljt
    vmovupd (%r12,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    add $4, %rax
    jmp .Ljv
.Ljt:
    cmp %rsi, %rax
    jge .Ljd
    vmovsd (%r12,%rax,8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rax,8)
    inc %rax
    jmp .Ljt
.Ljd:
    add %r13, %r12
    dec %r11
    jnz .Lk
    add %r13, %rcx
    dec %r10
    jnz .Li
    vzeroupper
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
