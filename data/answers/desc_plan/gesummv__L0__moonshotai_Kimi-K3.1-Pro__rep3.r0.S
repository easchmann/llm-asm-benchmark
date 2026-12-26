    .text
    .globl gesummv
    .type gesummv, @function
    .p2align 4
gesummv:
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    xorl %eax, %eax

.Lrow_loop:
    cmpq %rdi, %rax
    jge .Ldone

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    movq %rdi, %r10
    andq $-4, %r10
    xorl %r11d, %r11d

.Lvector_loop:
    cmpq %r10, %r11
    jge .Lreduce

    vmovupd (%r8,%r11,8), %ymm2

    vmovupd (%rsi,%r11,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    vmovupd (%rdx,%r11,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    addq $4, %r11
    jmp .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm5, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1

.Lscalar_loop:
    cmpq %rdi, %r11
    jge .Lfinish_row

    vmovsd (%r8,%r11,8), %xmm2

    vmovsd (%rsi,%r11,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    vmovsd (%rdx,%r11,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1

    addq $1, %r11
    jmp .Lscalar_loop

.Lfinish_row:
    vmovsd %xmm0, (%rcx,%rax,8)

    vmulsd %xmm14, %xmm0, %xmm0
    vmulsd %xmm15, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rax,8)

    addq $1, %rax
    leaq (%rsi,%rdi,8), %rsi
    leaq (%rdx,%rdi,8), %rdx
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
