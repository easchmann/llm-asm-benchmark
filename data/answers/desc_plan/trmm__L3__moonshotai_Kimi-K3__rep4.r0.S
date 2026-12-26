    .text
    .p2align 4
    .globl trmm
    .type trmm, @function
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13

    movq %rdi, %r12
    shlq $3, %r12              # r12 = 8*m, A row stride
    movq %rsi, %r13
    shlq $3, %r13              # r13 = 8*n, B row stride
    movq %rdx, %r11            # r11 = &A[i,i], initially &A[0,0]
    movq %rcx, %rbx            # rbx = &B[i,0], initially B
    movq %rsi, %rcx
    andq $-4, %rcx             # rcx = n rounded down to a multiple of 4
    xorl %r8d, %r8d            # i = 0

    vshufpd $0, %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  # ymm0 = alpha in all lanes

.Lrow_loop:
    cmpq %rdi, %r8
    jge .Ldone
    xorl %r9d, %r9d            # j = 0

.Lvector_cols:
    cmpq %rcx, %r9
    jge .Lscalar_cols

    movq %rdi, %r10
    subq %r8, %r10
    subq $1, %r10              # q = m - i - 1
    movq %r11, %rax            # rax = &A[i,i]
    leaq (%rbx,%r9,8), %rdx    # rdx = &B[i,j]
    vxorpd %ymm1, %ymm1, %ymm1
    testq %r10, %r10
    jle .Lvector_finish

.Lvector_terms:
    addq %r12, %rax            # next A[k,i], k increases
    addq %r13, %rdx            # next B[k,j]
    vbroadcastsd (%rax), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    subq $1, %r10
    jg .Lvector_terms

.Lvector_finish:
    vmovupd (%rbx,%r9,8), %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%r9,8)
    addq $4, %r9
    jmp .Lvector_cols

.Lscalar_cols:
    cmpq %rsi, %r9
    jge .Lnext_row

    movq %rdi, %r10
    subq %r8, %r10
    subq $1, %r10              # q = m - i - 1
    movq %r11, %rax            # rax = &A[i,i]
    leaq (%rbx,%r9,8), %rdx    # rdx = &B[i,j]
    vxorpd %xmm1, %xmm1, %xmm1
    testq %r10, %r10
    jle .Lscalar_finish

.Lscalar_terms:
    addq %r12, %rax            # next A[k,i]
    addq %r13, %rdx            # next B[k,j]
    vmovsd (%rax), %xmm2
    vmulsd (%rdx), %xmm2, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    subq $1, %r10
    jg .Lscalar_terms

.Lscalar_finish:
    vaddsd (%rbx,%r9,8), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rbx,%r9,8)
    addq $1, %r9
    jmp .Lscalar_cols

.Lnext_row:
    addq $1, %r8
    addq %r13, %rbx            # next B row
    addq %r12, %r11
    addq $8, %r11              # next A diagonal: +8*(m+1)
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
