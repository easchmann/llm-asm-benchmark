    .text
    .globl lu
    .type lu, @function
lu:
    pushq %rbx
    pushq %rbp
    pushq %r12
    leaq 0(,%rdi,8), %r9        # row stride in bytes
    xorl %r8d, %r8d             # info = 0
    xorl %ecx, %ecx             # k = 0
    movq %rsi, %rbx             # pointer to row k
    movq %r9, %rax
    imulq %rdi, %rax
    leaq (%rsi,%rax), %rbp      # end of matrix
    pcmpeqd %xmm7, %xmm7
    psrlq $1, %xmm7             # abs mask
.Lk:
    cmpq %rdi, %rcx
    jge .Ldone
    movsd (%rbx,%rcx,8), %xmm0
    andpd %xmm7, %xmm0
    movq %rcx, %r11             # p = k
    leaq 1(%rcx), %r10          # i = k+1
    leaq (%rbx,%rcx,8), %rax    # &A[k][k]
.Lf:
    cmpq %rdi, %r10
    jge .Lfd
    addq %r9, %rax
    movsd (%rax), %xmm1
    andpd %xmm7, %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Ln
    movapd %xmm1, %xmm0
    movq %r10, %r11
.Ln:
    incq %r10
    jmp .Lf
.Lfd:
    movq %r11, (%rdx,%rcx,8)
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jne .Lnz
    jp .Lnz
    testq %r8, %r8
    jnz .Lnext
    leaq 1(%rcx), %r8
    jmp .Lnext
.Lnz:
    cmpq %rcx, %r11
    je .Lnoswap
    movq %r11, %rax
    imulq %r9, %rax
    addq %rsi, %rax             # row p
    xorl %r10d, %r10d
.Ls:
    movsd (%rbx,%r10,8), %xmm1
    movsd (%rax,%r10,8), %xmm2
    movsd %xmm2, (%rbx,%r10,8)
    movsd %xmm1, (%rax,%r10,8)
    incq %r10
    cmpq %rdi, %r10
    jl .Ls
.Lnoswap:
    movsd (%rbx,%rcx,8), %xmm3  # pivot
    leaq (%rbx,%r9), %r12       # row k+1
.Le:
    cmpq %rbp, %r12
    jae .Lnext
    movsd (%r12,%rcx,8), %xmm0
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r12,%rcx,8)
    leaq 1(%rcx), %r10
.Lj:
    cmpq %rdi, %r10
    jge .Lenext
    movsd (%rbx,%r10,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r12,%r10,8), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%r12,%r10,8)
    incq %r10
    jmp .Lj
.Lenext:
    addq %r9, %r12
    jmp .Le
.Lnext:
    incq %rcx
    addq %r9, %rbx
    jmp .Lk
.Ldone:
    movq %r8, %rax
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
