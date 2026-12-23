.text
.globl trmv
.type trmv, @function
trmv:
    xorq %r8, %r8              # i = 0
    movq %rsi, %r9             # row pointer
    movq %rdi, %r11
    shlq $3, %r11              # row stride in bytes
.Lrow:
    cmpq %rdi, %r8
    jge .Ldone
    leaq 1(%r8), %r10          # count = i+1
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    xorq %rax, %rax
    movq %r10, %rsi
    andq $-8, %rsi             # vector limit (multiple of 8)
.Lvec8:
    cmpq %rsi, %rax
    jge .Lvec4check
    vmovupd (%r9,%rax,8), %ymm2
    vmovupd 32(%r9,%rax,8), %ymm3
    vmulpd (%rdx,%rax,8), %ymm2, %ymm2
    vmulpd 32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm1, %ymm1
    addq $8, %rax
    jmp .Lvec8
.Lvec4check:
    vaddpd %ymm1, %ymm0, %ymm0
    leaq 4(%rax), %rsi
    cmpq %r10, %rsi
    jg .Lreduce
    vmovupd (%r9,%rax,8), %ymm2
    vmulpd (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $4, %rax
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ltail:
    cmpq %r10, %rax
    jge .Lstore
    vmovsd (%r9,%rax,8), %xmm2
    vmulsd (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rax
    jmp .Ltail
.Lstore:
    vmovsd %xmm0, (%rcx,%r8,8)
    addq %r11, %r9
    incq %r8
    jmp .Lrow
.Ldone:
    vzeroupper
    ret
.size trmv, .-trmv
.section .note.GNU-stack,"",@progbits
