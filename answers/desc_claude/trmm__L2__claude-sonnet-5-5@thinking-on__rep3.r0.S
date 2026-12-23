    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    leaq (,%rdi,8), %rbx        # stride of A rows in bytes
    leaq (,%rsi,8), %r12        # stride of B rows in bytes
    movq %rcx, %r14             # &B[i][0]
    leaq (%rdx,%rbx), %r15      # &A[i+1][i]
    vbroadcastsd %xmm0, %ymm1
    xorq %r8, %r8               # i
.Liloop:
    cmpq %rdi, %r8
    jge .Ldone
    movq %rdi, %r10
    subq %r8, %r10
    decq %r10                   # count of k = m-i-1
    xorq %r9, %r9               # j
.Lj4:
    leaq 4(%r9), %rax
    cmpq %rsi, %rax
    jg .Ljtail
    vmovupd (%r14,%r9,8), %ymm2
    movq %r15, %rax
    leaq (%r14,%r12), %r11
    leaq (%r11,%r9,8), %r11
    movq %r10, %r13
    testq %r13, %r13
    jz .Lj4store
.Lk4:
    vbroadcastsd (%rax), %ymm3
    vmulpd (%r11), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq %rbx, %rax
    addq %r12, %r11
    decq %r13
    jnz .Lk4
.Lj4store:
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%r9,8)
    addq $4, %r9
    jmp .Lj4
.Ljtail:
    cmpq %rsi, %r9
    jge .Lnexti
    vmovsd (%r14,%r9,8), %xmm2
    movq %r15, %rax
    leaq (%r14,%r12), %r11
    leaq (%r11,%r9,8), %r11
    movq %r10, %r13
    testq %r13, %r13
    jz .Ljtstore
.Lk1:
    vmovsd (%rax), %xmm3
    vmulsd (%r11), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    addq %rbx, %rax
    addq %r12, %r11
    decq %r13
    jnz .Lk1
.Ljtstore:
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r14,%r9,8)
    incq %r9
    jmp .Ljtail
.Lnexti:
    addq %r12, %r14
    addq %rbx, %r15
    addq $8, %r15
    incq %r8
    jmp .Liloop
.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
