    .text
    .globl lu
    .type lu, @function
lu:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    xorl %r9d, %r9d             # info = 0
    movq %rdi, %r10
    shlq $3, %r10               # stride in bytes
    xorl %r8d, %r8d             # k = 0
    movq %rsi, %rbx             # diag pointer
    pcmpeqd %xmm7, %xmm7
    psrlq $1, %xmm7             # abs mask
.Lk:
    cmpq %rdi, %r8
    jge .Ldone
    movq %r8, %r13
    imulq %r10, %r13
    addq %rsi, %r13             # r13 = row k start
    movq %r8, %r11              # p = k
    movsd (%rbx), %xmm1
    andpd %xmm7, %xmm1
    leaq 1(%r8), %rcx           # i
    leaq (%rbx,%r10), %rax
.Lsearch:
    cmpq %rdi, %rcx
    jge .Lsdone
    movsd (%rax), %xmm0
    andpd %xmm7, %xmm0
    ucomisd %xmm1, %xmm0
    jbe .Lsnext
    movq %rcx, %r11
    movapd %xmm0, %xmm1
.Lsnext:
    incq %rcx
    addq %r10, %rax
    jmp .Lsearch
.Lsdone:
    movq %r11, (%rdx,%r8,8)
    movq %r11, %rcx
    imulq %r10, %rcx
    addq %rsi, %rcx             # rcx = row p start
    xorpd %xmm2, %xmm2
    movsd (%rcx,%r8,8), %xmm3
    ucomisd %xmm2, %xmm3
    jp .Lnonzero
    je .Lzero
.Lnonzero:
    cmpq %r8, %r11
    je .Lnoswap
    xorl %r14d, %r14d
.Lswap:
    cmpq %rdi, %r14
    jge .Lnoswap
    movsd (%r13,%r14,8), %xmm0
    movsd (%rcx,%r14,8), %xmm1
    movsd %xmm1, (%r13,%r14,8)
    movsd %xmm0, (%rcx,%r14,8)
    incq %r14
    jmp .Lswap
.Lnoswap:
    movsd (%rbx), %xmm1         # pivot
    leaq 1(%r8), %rcx
    leaq (%rbx,%r10), %rax
.Ldiv:
    cmpq %rdi, %rcx
    jge .Lupd
    movsd (%rax), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    incq %rcx
    addq %r10, %rax
    jmp .Ldiv
.Lzero:
    testq %r9, %r9
    jne .Lupd
    leaq 1(%r8), %r9
.Lupd:
    movq %rdi, %rcx
    subq %r8, %rcx
    decq %rcx                   # rows remaining
    jle .Lknext
    leaq 1(%r8), %rax
    imulq %r10, %rax
    leaq (%rsi,%rax), %r12      # row k+1 start
.Lrow:
    vbroadcastsd (%r12,%r8,8), %ymm0
    leaq 1(%r8), %r14           # j
.Lvec:
    movq %rdi, %rax
    subq %r14, %rax
    cmpq $4, %rax
    jl .Lscal
    vmovupd (%r13,%r14,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r12,%r14,8), %ymm2
    vsubpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%r14,8)
    addq $4, %r14
    jmp .Lvec
.Lscal:
    cmpq %rdi, %r14
    jge .Lrnext
    vmovsd (%r13,%r14,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r12,%r14,8), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%r14,8)
    incq %r14
    jmp .Lscal
.Lrnext:
    addq %r10, %r12
    decq %rcx
    jg .Lrow
    vzeroupper
.Lknext:
    incq %r8
    addq %r10, %rbx
    addq $8, %rbx
    jmp .Lk
.Ldone:
    movq %r9, %rax
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
