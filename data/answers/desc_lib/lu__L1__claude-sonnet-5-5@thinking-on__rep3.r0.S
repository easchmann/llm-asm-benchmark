    .text
    .globl lu
    .type lu, @function
lu:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rdi, %rbx
    shlq $3, %rbx              # row stride in bytes
    xorl %r9d, %r9d            # info
    xorl %r8d, %r8d            # k
.Lk:
    cmpq %rdi, %r8
    jge .Ldone
    movq %r8, %rax
    imulq %rbx, %rax
    leaq (%rsi,%rax), %r10     # row k base
    leaq (%r10,%r8,8), %r11    # &A[k][k]
    movsd (%r11), %xmm0
    andpd .Labsmask(%rip), %xmm0
    movq %r8, %rcx             # p = k
    movq %r11, %r12
    leaq 1(%r8), %r13
.Lscan:
    cmpq %rdi, %r13
    jge .Lscandone
    addq %rbx, %r12
    movsd (%r12), %xmm1
    andpd .Labsmask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lnoupd
    movapd %xmm1, %xmm0
    movq %r13, %rcx
.Lnoupd:
    incq %r13
    jmp .Lscan
.Lscandone:
    movq %rcx, (%rdx,%r8,8)
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne .Lnonzero
    jp .Lnonzero
    testq %r9, %r9
    jne .Lupdate
    leaq 1(%r8), %r9
    jmp .Lupdate
.Lnonzero:
    cmpq %r8, %rcx
    je .Ldiv
    movq %rcx, %rax
    imulq %rbx, %rax
    leaq (%rsi,%rax), %r12     # pivot row base
    xorl %eax, %eax
.Lswap:
    cmpq %rdi, %rax
    jge .Ldiv
    movsd (%r10,%rax,8), %xmm1
    movsd (%r12,%rax,8), %xmm2
    movsd %xmm2, (%r10,%rax,8)
    movsd %xmm1, (%r12,%rax,8)
    incq %rax
    jmp .Lswap
.Ldiv:
    movsd (%r10,%r8,8), %xmm4
    leaq (%r10,%r8,8), %r15
    addq %rbx, %r15
    leaq 1(%r8), %r13
.Ldl:
    cmpq %rdi, %r13
    jge .Lupdate
    movsd (%r15), %xmm1
    divsd %xmm4, %xmm1
    movsd %xmm1, (%r15)
    addq %rbx, %r15
    incq %r13
    jmp .Ldl
.Lupdate:
    leaq (%r10,%r8,8), %r14    # &A[k][k]
    leaq (%r14,%rbx), %r15     # &A[i][k]
    movq %rdi, %r12
    subq %r8, %r12
    decq %r12                  # count = n-1-k
    leaq 1(%r8), %r13
.Lui:
    cmpq %rdi, %r13
    jge .Lnext
    movsd (%r15), %xmm1
    movl $1, %eax
.Luj:
    cmpq %r12, %rax
    jg .Lujdone
    movsd (%r14,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r15,%rax,8), %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm3, (%r15,%rax,8)
    incq %rax
    jmp .Luj
.Lujdone:
    addq %rbx, %r15
    incq %r13
    jmp .Lui
.Lnext:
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
    .balign 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .section .note.GNU-stack,"",@progbits
