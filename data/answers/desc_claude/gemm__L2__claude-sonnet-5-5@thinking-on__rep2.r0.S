.text
.globl gemm
gemm:
    pushq %rbx
    pushq %r12
    vbroadcastsd %xmm1, %ymm1
    xorq %r10, %r10
.Li:
    cmpq %rdi, %r10
    jge .Ldone
    xorl %eax, %eax
.Ls4:
    leaq 4(%rax), %r11
    cmpq %rsi, %r11
    jg .Ls1
    vmulpd (%rcx,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    movq %r11, %rax
    jmp .Ls4
.Ls1:
    cmpq %rsi, %rax
    jge .Lsdone
    vmulsd (%rcx,%rax,8), %xmm1, %xmm2
    vmovsd %xmm2, (%rcx,%rax,8)
    incq %rax
    jmp .Ls1
.Lsdone:
    xorq %r12, %r12
    movq %r9, %rbx
.Lk:
    cmpq %rdx, %r12
    jge .Lkdone
    vmovsd (%r8,%r12,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm3
    xorl %eax, %eax
.Lj4:
    leaq 4(%rax), %r11
    cmpq %rsi, %r11
    jg .Lj1
    vmulpd (%rbx,%rax,8), %ymm3, %ymm4
    vaddpd (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    movq %r11, %rax
    jmp .Lj4
.Lj1:
    cmpq %rsi, %rax
    jge .Ljd
    vmulsd (%rbx,%rax,8), %xmm2, %xmm4
    vaddsd (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rax,8)
    incq %rax
    jmp .Lj1
.Ljd:
    leaq (%rbx,%rsi,8), %rbx
    incq %r12
    jmp .Lk
.Lkdone:
    leaq (%rcx,%rsi,8), %rcx
    leaq (%r8,%rdx,8), %r8
    incq %r10
    jmp .Li
.Ldone:
    vzeroupper
    popq %r12
    popq %rbx
    ret
.section .note.GNU-stack,"",@progbits
