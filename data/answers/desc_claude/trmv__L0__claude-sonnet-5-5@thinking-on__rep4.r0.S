    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorq %r8, %r8              # i = 0
    movq %rsi, %r9             # row pointer
    leaq (,%rdi,8), %rax       # row stride in bytes
.Lrow:
    cmpq %rdi, %r8
    jge .Ldone
    leaq 1(%r8), %r11          # count = i+1
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm1, %xmm1, %xmm1
    xorq %r10, %r10            # j = 0
    movq %r11, %rsi
    andq $-4, %rsi             # vector limit
    # note: rsi reused as limit; L pointer kept in r9
.Lvec:
    cmpq %rsi, %r10
    jge .Ltail
    vmovupd (%r9,%r10,8), %ymm2
    vmovupd (%rdx,%r10,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $4, %r10
    jmp .Lvec
.Ltail:
    cmpq %r11, %r10
    jge .Lreduce
    vmovsd (%r9,%r10,8), %xmm2
    vmulsd (%rdx,%r10,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %r10
    jmp .Ltail
.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%r8,8)
    addq %rax, %r9
    incq %r8
    jmp .Lrow
.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
