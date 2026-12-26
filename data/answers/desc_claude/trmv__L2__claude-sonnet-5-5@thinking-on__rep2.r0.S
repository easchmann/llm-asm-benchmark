.text
.globl trmv
.type trmv, @function
trmv:
    xorq %r8, %r8              # i = 0
    movq %rsi, %r9             # row pointer
.Lrow:
    cmpq %rdi, %r8
    jge .Ldone
    leaq 1(%r8), %r10          # cnt = i+1
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm1, %xmm1, %xmm1
    xorq %r11, %r11            # j = 0
    movq %r10, %rax
    andq $-4, %rax             # vector limit
.Lvec:
    cmpq %rax, %r11
    jge .Ltail
    vmovupd (%r9,%r11,8), %ymm2
    vmovupd (%rdx,%r11,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $4, %r11
    jmp .Lvec
.Ltail:
    cmpq %r10, %r11
    jge .Lreduce
    vmovsd (%r9,%r11,8), %xmm2
    vmulsd (%rdx,%r11,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %r11
    jmp .Ltail
.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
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
