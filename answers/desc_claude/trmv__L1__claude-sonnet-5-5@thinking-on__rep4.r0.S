.text
.globl trmv
.type trmv, @function
trmv:
    xorl %r8d, %r8d            # i = 0
    movq %rsi, %r9             # row pointer
.Lrow:
    cmpq %rdi, %r8
    jge .Ldone
    leaq 1(%r8), %r10          # cnt = i+1
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm1, %xmm1, %xmm1
    xorl %eax, %eax            # j = 0
    movq %r10, %r11
    andq $-4, %r11             # vector limit
.Lvec:
    cmpq %r11, %rax
    jge .Lvecend
    vmovupd (%r9,%rax,8), %ymm2
    vmulpd (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $4, %rax
    jmp .Lvec
.Lvecend:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ltail:
    cmpq %r10, %rax
    jge .Lstore
    vmovsd (%r9,%rax,8), %xmm2
    vmulsd (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rax
    jmp .Ltail
.Lstore:
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%r8,8)
    leaq (%r9,%rdi,8), %r9     # next row
    incq %r8
    jmp .Lrow
.Ldone:
    vzeroupper
    ret
.size trmv, .-trmv
.section .note.GNU-stack,"",@progbits
