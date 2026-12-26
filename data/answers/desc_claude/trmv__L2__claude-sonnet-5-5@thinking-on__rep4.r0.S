.text
.globl trmv
.type trmv,@function
trmv:
    xorq %r8, %r8              # i = 0
    movq %rsi, %r9             # row pointer
.Lrow:
    cmpq %rdi, %r8
    jge .Ldone
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm1, %xmm1, %xmm1
    leaq 1(%r8), %r10          # count = i+1
    xorq %rax, %rax            # j = 0
    movq %r10, %r11
    andq $-4, %r11             # vector limit
.Lvec:
    cmpq %r11, %rax
    jge .Ltail
    vmovupd (%r9,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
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
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%r8,8)
    leaq (%r9,%rdi,8), %r9     # next row
    incq %r8
    jmp .Lrow
.Ldone:
    vzeroupper
    ret
.size trmv,.-trmv
.section .note.GNU-stack,"",@progbits
