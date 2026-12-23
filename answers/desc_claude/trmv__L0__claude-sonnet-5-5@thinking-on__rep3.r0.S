    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorq %r8, %r8              # i = 0
    movq %rsi, %r9             # row pointer
    leaq (,%rdi,8), %r11       # row stride in bytes
.Lrow:
    cmpq %rdi, %r8
    jge .Ldone
    leaq 1(%r8), %r10          # count = i+1
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm1, %xmm1, %xmm1
    xorq %rax, %rax            # j = 0
    movq %r10, %rsi
    andq $-4, %rsi             # vector limit
.Lvec:
    cmpq %rsi, %rax
    jge .Ltail
    vmovupd (%r9,%rax,8), %ymm2
    vmulpd (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $4, %rax
    jmp .Lvec
.Ltail:
    cmpq %r10, %rax
    jge .Lred
    vmovsd (%r9,%rax,8), %xmm2
    vmulsd (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rax
    jmp .Ltail
.Lred:
    vextractf128 $1, %ymm0, %xmm3
    vaddpd %xmm3, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%r8,8)
    addq %r11, %r9
    incq %r8
    jmp .Lrow
.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
