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
    xorq %r8, %r8              # k
    xorq %r9, %r9              # info
    pcmpeqd %xmm7, %xmm7
    psrlq $1, %xmm7            # abs mask
.Lk:
    cmpq %rdi, %r8
    jge .Ldone
    movq %r8, %r12
    imulq %r10, %r12
    addq %rsi, %r12            # row k base
    movq %r8, %r11             # p = k
    movsd (%r12,%r8,8), %xmm1
    andpd %xmm7, %xmm1
    leaq 1(%r8), %rcx
    leaq (%r12,%r10), %rbx
    leaq (%rbx,%r8,8), %rbx    # &A[k+1][k]
.Lsearch:
    cmpq %rdi, %rcx
    jge .Lsd
    movsd (%rbx), %xmm0
    andpd %xmm7, %xmm0
    ucomisd %xmm1, %xmm0
    jbe .Lskip
    movapd %xmm0, %xmm1
    movq %rcx, %r11
.Lskip:
    incq %rcx
    addq %r10, %rbx
    jmp .Lsearch
.Lsd:
    movq %r11, (%rdx,%r8,8)
    movq %r11, %r13
    imulq %r10, %r13
    addq %rsi, %r13            # row p base
    movsd (%r13,%r8,8), %xmm0
    pxor %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jp .Lnonzero
    je .Lzero
.Lnonzero:
    cmpq %r8, %r11
    je .Lnoswap
    xorq %rcx, %rcx
.Lswap:
    cmpq %rdi, %rcx
    jge .Lnoswap
    movsd (%r12,%rcx,8), %xmm0
    movsd (%r13,%rcx,8), %xmm1
    movsd %xmm1, (%r12,%rcx,8)
    movsd %xmm0, (%r13,%rcx,8)
    incq %rcx
    jmp .Lswap
.Lnoswap:
    movsd (%r12,%r8,8), %xmm2
    leaq 1(%r8), %rcx
    leaq (%r12,%r10), %rbx
    leaq (%rbx,%r8,8), %rbx
.Ldiv:
    cmpq %rdi, %rcx
    jge .Lupdate
    movsd (%rbx), %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, (%rbx)
    incq %rcx
    addq %r10, %rbx
    jmp .Ldiv
.Lzero:
    testq %r9, %r9
    jnz .Lupdate
    leaq 1(%r8), %r9
.Lupdate:
    movq %rdi, %rbp
    subq %r8, %rbp
    decq %rbp                  # m = n-k-1
    leaq 8(%r12,%r8,8), %r15   # &A[k][k+1]
    leaq (%r12,%r10), %r14
    leaq 8(%r14,%r8,8), %r14   # &A[k+1][k+1]
    leaq 1(%r8), %rcx
.Lrow:
    cmpq %rdi, %rcx
    jge .Lrowdone
    vbroadcastsd -8(%r14), %ymm3
    xorq %rax, %rax
.Lvec:
    leaq 4(%rax), %rbx
    cmpq %rbp, %rbx
    jg .Ltail
    vmovupd (%r15,%rax,8), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd (%r14,%rax,8), %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rax,8)
    movq %rbx, %rax
    jmp .Lvec
.Ltail:
    cmpq %rbp, %rax
    jge .Lnextrow
    vmovsd (%r15,%rax,8), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd (%r14,%rax,8), %xmm1
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%rax,8)
    incq %rax
    jmp .Ltail
.Lnextrow:
    incq %rcx
    addq %r10, %r14
    jmp .Lrow
.Lrowdone:
    vzeroupper
    incq %r8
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
