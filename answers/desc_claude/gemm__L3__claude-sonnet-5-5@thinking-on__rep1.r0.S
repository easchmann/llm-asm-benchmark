    .text
    .globl gemm
    .type gemm, @function
gemm:
    push %rbx
    vbroadcastsd %xmm0, %ymm0        # alpha
    vbroadcastsd %xmm1, %ymm1        # beta
.Li:
    test %rdi, %rdi
    jz .Ldone
    # scale row of C by beta
    xor %r11, %r11
.Ls4:
    lea 4(%r11), %rbx
    cmp %rsi, %rbx
    ja .Ls1
    vmulpd (%rcx,%r11,8), %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%r11,8)
    mov %rbx, %r11
    jmp .Ls4
.Ls1:
    cmp %rsi, %r11
    jae .Lsdone
    vmulsd (%rcx,%r11,8), %xmm1, %xmm3
    vmovsd %xmm3, (%rcx,%r11,8)
    inc %r11
    jmp .Ls1
.Lsdone:
    mov %rdx, %r10                   # k counter
    mov %r9, %rax                    # B row pointer
.Lk:
    vmulsd (%r8), %xmm0, %xmm2       # alpha*A[i][k]
    vbroadcastsd %xmm2, %ymm2
    xor %r11, %r11
.Lj4:
    lea 4(%r11), %rbx
    cmp %rsi, %rbx
    ja .Lj1
    vmulpd (%rax,%r11,8), %ymm2, %ymm3
    vaddpd (%rcx,%r11,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r11,8)
    mov %rbx, %r11
    jmp .Lj4
.Lj1:
    cmp %rsi, %r11
    jae .Ljdone
    vmulsd (%rax,%r11,8), %xmm2, %xmm3
    vaddsd (%rcx,%r11,8), %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%r11,8)
    inc %r11
    jmp .Lj1
.Ljdone:
    add $8, %r8
    lea (%rax,%rsi,8), %rax
    dec %r10
    jnz .Lk
    lea (%rcx,%rsi,8), %rcx
    dec %rdi
    jmp .Li
.Ldone:
    vzeroupper
    pop %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
