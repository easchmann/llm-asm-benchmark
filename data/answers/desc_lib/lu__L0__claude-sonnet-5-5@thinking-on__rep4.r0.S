    .text
    .globl lu
    .type lu, @function
lu:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rdi, %r10
    shlq $3, %r10              # row stride in bytes
    movq %rsi, %r12            # pointer to A[k*n+k]
    xorl %r8d, %r8d            # k
    xorl %r9d, %r9d            # info
    pcmpeqd %xmm7, %xmm7
    psrlq $1, %xmm7            # abs mask
.Lk:
    cmpq %rdi, %r8
    jge .Ldone
    movq %r8, %r11             # p
    movq %r12, %r14            # pointer to A[p*n+k]
    movsd (%r12), %xmm0
    andpd %xmm7, %xmm0
    leaq 1(%r8), %rcx
    leaq (%r12,%r10), %r13
.Lscan:
    cmpq %rdi, %rcx
    jge .Lscand
    movsd (%r13), %xmm1
    andpd %xmm7, %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lskip
    movapd %xmm1, %xmm0
    movq %rcx, %r11
    movq %r13, %r14
.Lskip:
    incq %rcx
    addq %r10, %r13
    jmp .Lscan
.Lscand:
    movq %r11, (%rdx,%r8,8)
    movsd (%r14), %xmm1
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jp .Lnz
    jne .Lnz
    testq %r9, %r9
    jne .Lupd
    leaq 1(%r8), %r9
    jmp .Lupd
.Lnz:
    cmpq %r8, %r11
    je .Ldiv
    movq %r8, %rax
    imulq %r10, %rax
    addq %rsi, %rax
    movq %r11, %rbx
    imulq %r10, %rbx
    addq %rsi, %rbx
    xorl %ecx, %ecx
.Lswap:
    cmpq %rdi, %rcx
    jge .Ldiv
    movsd (%rax,%rcx,8), %xmm1
    movsd (%rbx,%rcx,8), %xmm2
    movsd %xmm2, (%rax,%rcx,8)
    movsd %xmm1, (%rbx,%rcx,8)
    incq %rcx
    jmp .Lswap
.Ldiv:
    movsd (%r12), %xmm3
    leaq (%r12,%r10), %r13
    leaq 1(%r8), %rcx
.Ldl:
    cmpq %rdi, %rcx
    jge .Lupd
    movsd (%r13), %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, (%r13)
    incq %rcx
    addq %r10, %r13
    jmp .Ldl
.Lupd:
    movq %rdi, %rbp
    subq %r8, %rbp
    decq %rbp                  # n-k-1
    jle .Lnext
    leaq (%r12,%r10), %r13
    movq %rbp, %r15            # rows remaining
.Lrow:
    movsd (%r13), %xmm2        # A[i,k]
    xorl %eax, %eax
.Lcol:
    movsd 8(%r12,%rax,8), %xmm1
    mulsd %xmm2, %xmm1
    movsd 8(%r13,%rax,8), %xmm4
    subsd %xmm1, %xmm4
    movsd %xmm4, 8(%r13,%rax,8)
    incq %rax
    cmpq %rbp, %rax
    jl .Lcol
    addq %r10, %r13
    decq %r15
    jnz .Lrow
.Lnext:
    incq %r8
    leaq 8(%r12,%r10), %r12
    jmp .Lk
.Ldone:
    movq %r9, %rax
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
