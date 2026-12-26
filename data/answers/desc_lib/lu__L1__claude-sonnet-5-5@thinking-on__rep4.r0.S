    .text
    .globl lu
    .type lu, @function
lu:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rdi, %rcx            # n (kept in rdi)
    leaq (,%rdi,8), %r10       # row stride in bytes
    xorl %r8d, %r8d            # k
    xorl %r9d, %r9d            # info
    pcmpeqd %xmm7, %xmm7
    psrlq $1, %xmm7            # abs mask
.Lk:
    cmpq %rdi, %r8
    jge .Ldone
    movq %r8, %rax
    imulq %rdi, %rax           # k*n
    addq %r8, %rax
    leaq (%rsi,%rax,8), %r11   # &A[k][k]
    movsd (%r11), %xmm0
    andpd %xmm7, %xmm0
    movq %r8, %rbx             # p
    leaq 1(%r8), %r12          # i
    leaq (%r11,%r10), %r13
.Ls:
    cmpq %rdi, %r12
    jge .Lsd
    movsd (%r13), %xmm1
    andpd %xmm7, %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lsk
    movapd %xmm1, %xmm0
    movq %r12, %rbx
.Lsk:
    addq %r10, %r13
    incq %r12
    jmp .Ls
.Lsd:
    movq %rbx, (%rdx,%r8,8)
    movq %rbx, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    movsd (%rsi,%rax,8), %xmm1  # A[p][k]
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jp .Lnz
    je .Lzero
.Lnz:
    cmpq %r8, %rbx
    je .Lnoswap
    movq %r8, %r14
    imulq %rdi, %r14
    leaq (%rsi,%r14,8), %r14   # row k
    movq %rbx, %r15
    imulq %rdi, %r15
    leaq (%rsi,%r15,8), %r15   # row p
    xorl %ecx, %ecx
.Lsw:
    cmpq %rdi, %rcx
    jge .Lnoswap
    movsd (%r14,%rcx,8), %xmm1
    movsd (%r15,%rcx,8), %xmm2
    movsd %xmm2, (%r14,%rcx,8)
    movsd %xmm1, (%r15,%rcx,8)
    incq %rcx
    jmp .Lsw
.Lnoswap:
    movsd (%r11), %xmm3
    leaq 1(%r8), %r12
    leaq (%r11,%r10), %r13
.Ldv:
    cmpq %rdi, %r12
    jge .Lupd
    movsd (%r13), %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, (%r13)
    addq %r10, %r13
    incq %r12
    jmp .Ldv
.Lzero:
    testq %r9, %r9
    jne .Lupd
    leaq 1(%r8), %r9
.Lupd:
    movq %rdi, %r14
    subq %r8, %r14
    decq %r14                  # n-k-1
    jle .Lnext
    leaq 1(%r8), %r12
    leaq (%r11,%r10), %r13     # &A[i][k]
.Lui:
    cmpq %rdi, %r12
    jge .Lnext
    movsd (%r13), %xmm4
    movl $1, %r15d
.Luj:
    cmpq %r14, %r15
    jg .Lujd
    movsd (%r11,%r15,8), %xmm5
    mulsd %xmm4, %xmm5
    movsd (%r13,%r15,8), %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm6, (%r13,%r15,8)
    incq %r15
    jmp .Luj
.Lujd:
    addq %r10, %r13
    incq %r12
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
    .section .note.GNU-stack,"",@progbits
