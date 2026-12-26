    .text
    .globl lu
    .type lu, @function
lu:
    push %rbx
    push %r12
    push %r13
    xorq %r9, %r9              # info
    leaq (,%rdi,8), %r10       # row stride in bytes
    xorq %rcx, %rcx            # k
    movq %rsi, %r11            # pointer to row k
    pcmpeqd %xmm7, %xmm7
    psrlq $1, %xmm7            # abs mask
.Lk:
    cmpq %rdi, %rcx
    jge .Ldone
    movsd (%r11,%rcx,8), %xmm0
    andpd %xmm7, %xmm0
    movq %rcx, %r8             # p = k
    leaq 1(%rcx), %rax         # i
    leaq (%r11,%r10), %r12
    leaq (%r12,%rcx,8), %r12   # &A[k+1][k]
.Lsearch:
    cmpq %rdi, %rax
    jge .Lsdone
    movsd (%r12), %xmm1
    andpd %xmm7, %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lskip
    movapd %xmm1, %xmm0
    movq %rax, %r8
.Lskip:
    addq %r10, %r12
    incq %rax
    jmp .Lsearch
.Lsdone:
    movq %r8, (%rdx,%rcx,8)
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne .Lnonzero
    jp .Lnonzero
    testq %r9, %r9
    jnz .Lnext
    leaq 1(%rcx), %r9
    jmp .Lnext
.Lnonzero:
    cmpq %rcx, %r8
    je .Lnoswap
    movq %r8, %rbx
    imulq %r10, %rbx
    addq %rsi, %rbx            # row p
    xorq %rax, %rax
.Lswap:
    cmpq %rdi, %rax
    jge .Lnoswap
    movsd (%r11,%rax,8), %xmm1
    movsd (%rbx,%rax,8), %xmm2
    movsd %xmm2, (%r11,%rax,8)
    movsd %xmm1, (%rbx,%rax,8)
    incq %rax
    jmp .Lswap
.Lnoswap:
    movsd (%r11,%rcx,8), %xmm2 # pivot
    leaq 1(%rcx), %rax         # i
    leaq (%r11,%r10), %r12     # row i
.Lrow:
    cmpq %rdi, %rax
    jge .Lnext
    movsd (%r12,%rcx,8), %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, (%r12,%rcx,8)
    movapd %xmm3, %xmm6
    unpcklpd %xmm6, %xmm6
    leaq 1(%rcx), %rbx         # j
.Lpair:
    leaq 2(%rbx), %r13
    cmpq %rdi, %r13
    jg .Ltail
    movupd (%r11,%rbx,8), %xmm4
    mulpd %xmm6, %xmm4
    movupd (%r12,%rbx,8), %xmm5
    subpd %xmm4, %xmm5
    movupd %xmm5, (%r12,%rbx,8)
    addq $2, %rbx
    jmp .Lpair
.Ltail:
    cmpq %rdi, %rbx
    jge .Lrowend
    movsd (%r11,%rbx,8), %xmm4
    mulsd %xmm3, %xmm4
    movsd (%r12,%rbx,8), %xmm5
    subsd %xmm4, %xmm5
    movsd %xmm5, (%r12,%rbx,8)
.Lrowend:
    addq %r10, %r12
    incq %rax
    jmp .Lrow
.Lnext:
    incq %rcx
    addq %r10, %r11
    jmp .Lk
.Ldone:
    movq %r9, %rax
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
