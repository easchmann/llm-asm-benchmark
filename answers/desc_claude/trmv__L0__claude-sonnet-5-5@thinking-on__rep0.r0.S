    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorl %r8d, %r8d            # i = 0
    movq %rsi, %r9             # row pointer
    leaq (,%rdi,8), %rax       # row stride in bytes
.Lrow:
    cmpq %rdi, %r8
    jge .Ldone
    leaq 1(%r8), %r10          # count = i+1
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm1, %xmm1, %xmm1
    xorl %r11d, %r11d          # j = 0
    leaq -3(%r10), %rsi        # limit for vector loop (count-3)
.Lvec:
    cmpq %rsi, %r11
    jge .Lvecend
    vmovupd (%r9,%r11,8), %ymm2
    vmulpd (%rdx,%r11,8), %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $4, %r11
    jmp .Lvec
.Lvecend:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm1
.Ltail:
    cmpq %r10, %r11
    jge .Lstore
    vmovsd (%r9,%r11,8), %xmm2
    vmulsd (%rdx,%r11,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %r11
    jmp .Ltail
.Lstore:
    vmovsd %xmm1, (%rcx,%r8,8)
    addq %rax, %r9
    incq %r8
    jmp .Lrow
.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
