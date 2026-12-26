    .text
    .globl lu
    .type lu, @function
lu:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    xorl %r15d, %r15d            # info
    xorl %r8d, %r8d              # k
    movabsq $0x7fffffffffffffff, %rcx
    movq %rcx, %xmm7             # abs mask
    movq %rdi, %r9
    shlq $3, %r9                 # row stride in bytes
.Lk:
    cmpq %rdi, %r8
    jge .Ldone
    movq %r8, %r11
    imulq %r9, %r11
    addq %rsi, %r11              # r11 = row k
    leaq (%r11,%r8,8), %r10      # r10 = &A[k][k]
    movq %r8, %rbx               # p
    movsd (%r10), %xmm0
    andpd %xmm7, %xmm0
    leaq 1(%r8), %rcx            # i
    leaq (%r10,%r9), %r12
.Lsrch:
    cmpq %rdi, %rcx
    jge .Lsdone
    movsd (%r12), %xmm1
    andpd %xmm7, %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lskip
    movapd %xmm1, %xmm0
    movq %rcx, %rbx
.Lskip:
    incq %rcx
    addq %r9, %r12
    jmp .Lsrch
.Lsdone:
    movq %rbx, (%rdx,%r8,8)
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp .Lnz
    jne .Lnz
    testq %r15, %r15
    jnz .Lnext
    leaq 1(%r8), %r15
    jmp .Lnext
.Lnz:
    cmpq %r8, %rbx
    je .Lnoswap
    movq %rbx, %r12
    imulq %r9, %r12
    addq %rsi, %r12              # row p
    xorl %r14d, %r14d
.Lsw:
    cmpq %rdi, %r14
    jge .Lnoswap
    movsd (%r11,%r14,8), %xmm1
    movsd (%r12,%r14,8), %xmm2
    movsd %xmm2, (%r11,%r14,8)
    movsd %xmm1, (%r12,%r14,8)
    incq %r14
    jmp .Lsw
.Lnoswap:
    movsd (%r10), %xmm2          # pivot
    leaq 1(%r8), %r13            # i
    leaq (%r10,%r9), %r12
    subq %r8, %r12
    subq %r8, %r12
    subq %r8, %r12
    subq %r8, %r12
    subq %r8, %r12
    subq %r8, %r12
    subq %r8, %r12
    subq %r8, %r12               # r12 = row k+1 start
.Lrow:
    cmpq %rdi, %r13
    jge .Lnext
    movsd (%r12,%r8,8), %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, (%r12,%r8,8)
    vbroadcastsd %xmm3, %ymm3
    leaq 1(%r8), %r14
.Lv:
    leaq 4(%r14), %rax
    cmpq %rdi, %rax
    jg .Ltail
    vmovupd (%r11,%r14,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd (%r12,%r14,8), %ymm5
    vsubpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r12,%r14,8)
    movq %rax, %r14
    jmp .Lv
.Ltail:
    cmpq %rdi, %r14
    jge .Lrowend
    movsd (%r11,%r14,8), %xmm4
    mulsd %xmm3, %xmm4
    movsd (%r12,%r14,8), %xmm5
    subsd %xmm4, %xmm5
    movsd %xmm5, (%r12,%r14,8)
    incq %r14
    jmp .Ltail
.Lrowend:
    incq %r13
    addq %r9, %r12
    jmp .Lrow
.Lnext:
    incq %r8
    jmp .Lk
.Ldone:
    vzeroupper
    movq %r15, %rax
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
