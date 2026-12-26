    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
    pushq %rbx
    xorl %eax, %eax                  # i = 0
    movq %rdi, %r11
    shlq $3, %r11                    # row stride in bytes
    movq %rdi, %r10
    andq $-4, %r10                   # vector loop limit
.Lrow:
    cmpq %rdi, %rax
    jge .Ldone
    vxorpd %ymm2, %ymm2, %ymm2       # acc A
    vxorpd %ymm3, %ymm3, %ymm3       # acc B
    xorl %ebx, %ebx                  # j = 0
.Lvec:
    cmpq %r10, %rbx
    jge .Lreduce
    vmovupd (%r8,%rbx,8), %ymm4
    vmovupd (%rsi,%rbx,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    vmovupd (%rdx,%rbx,8), %ymm6
    vmulpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm6, %ymm3, %ymm3
    addq $4, %rbx
    jmp .Lvec
.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
.Ltail:
    cmpq %rdi, %rbx
    jge .Lfin
    vmovsd (%r8,%rbx,8), %xmm4
    vmulsd (%rsi,%rbx,8), %xmm4, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2
    vmulsd (%rdx,%rbx,8), %xmm4, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3
    incq %rbx
    jmp .Ltail
.Lfin:
    vmovsd %xmm2, (%rcx,%rax,8)      # tmp[i]
    vmulsd %xmm0, %xmm2, %xmm2       # alpha * tmp
    vmulsd %xmm1, %xmm3, %xmm3       # beta * y
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%rax,8)
    addq %r11, %rsi
    addq %r11, %rdx
    incq %rax
    jmp .Lrow
.Ldone:
    vzeroupper
    popq %rbx
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
