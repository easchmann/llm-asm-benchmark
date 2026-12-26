    .text
    .globl lu
    .type lu, @function
lu:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movapd absmask(%rip), %xmm7
    movq %rdi, %r10
    shlq $3, %r10              # row stride in bytes
    xorl %r8d, %r8d            # k
    xorl %r9d, %r9d            # info
.Lk:
    cmpq %rdi, %r8
    jge .Ldone
    movq %r8, %r12
    imulq %rdi, %r12           # k*n
    leaq (%r12,%r8), %rbx
    leaq (%rsi,%rbx,8), %rbx   # &A[k][k]
    movq %r8, %rcx             # p
    movq %rbx, %r13            # &A[p][k]
    movsd (%rbx), %xmm0
    andpd %xmm7, %xmm0
    leaq 1(%r8), %rax          # i
    leaq (%rbx,%r10), %r11
.Lsrch:
    cmpq %rdi, %rax
    jge .Lsrchend
    movsd (%r11), %xmm1
    andpd %xmm7, %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lskip
    movapd %xmm1, %xmm0
    movq %rax, %rcx
    movq %r11, %r13
.Lskip:
    incq %rax
    addq %r10, %r11
    jmp .Lsrch
.Lsrchend:
    movq %rcx, (%rdx,%r8,8)
    movsd (%r13), %xmm1
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jp .Lnonzero
    jne .Lnonzero
    testq %r9, %r9
    jnz .Lupdate
    leaq 1(%r8), %r9
    jmp .Lupdate
.Lnonzero:
    cmpq %r8, %rcx
    je .Ldiv
    movq %rcx, %r14
    imulq %rdi, %r14
    leaq (%rsi,%r14,8), %r14   # row p
    leaq (%rsi,%r12,8), %r15   # row k
    xorl %eax, %eax
.Lswap:
    cmpq %rdi, %rax
    jge .Ldiv
    movsd (%r15,%rax,8), %xmm1
    movsd (%r14,%rax,8), %xmm2
    movsd %xmm2, (%r15,%rax,8)
    movsd %xmm1, (%r14,%rax,8)
    incq %rax
    jmp .Lswap
.Ldiv:
    movsd (%rbx), %xmm3
    leaq 1(%r8), %rax
    leaq (%rbx,%r10), %r11
.Ldivl:
    cmpq %rdi, %rax
    jge .Lupdate
    movsd (%r11), %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, (%r11)
    incq %rax
    addq %r10, %r11
    jmp .Ldivl
.Lupdate:
    movq %rdi, %r14
    subq %r8, %r14
    decq %r14                  # n-k-1
    leaq 1(%r8), %r15          # i
    leaq (%rbx,%r10), %r11
.Lui:
    cmpq %rdi, %r15
    jge .Lnextk
    movsd (%r11), %xmm4
    xorl %eax, %eax
.Luj:
    cmpq %r14, %rax
    jge .Lujend
    movsd 8(%rbx,%rax,8), %xmm5
    mulsd %xmm4, %xmm5
    movsd 8(%r11,%rax,8), %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm6, 8(%r11,%rax,8)
    incq %rax
    jmp .Luj
.Lujend:
    incq %r15
    addq %r10, %r11
    jmp .Lui
.Lnextk:
    incq %r8
    jmp .Lk
.Ldone:
    movq %r9, %rax
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size lu, .-lu

    .section .rodata
    .align 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .section .note.GNU-stack,"",@progbits
