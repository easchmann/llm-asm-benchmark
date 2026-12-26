    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    vbroadcastsd %xmm0, %ymm0
    movq %rsi, %rbx
    shlq $3, %rbx              # strideB bytes
    movq %rdi, %r12
    shlq $3, %r12              # strideA bytes
    movq %rcx, %r13            # B row i
    leaq (%rdx,%r12), %r14     # &A[(i+1)*m + i]
    leaq (%rcx,%rbx), %r15     # B row i+1
    xorq %r8, %r8              # i
.Liloop:
    cmpq %rdi, %r8
    jge .Ldone
    xorq %r9, %r9              # j
.Lvloop:
    leaq 4(%r9), %rax
    cmpq %rsi, %rax
    jg .Lsloop
    vmovupd (%r13,%r9,8), %ymm1
    movq %rdi, %r10
    subq %r8, %r10
    decq %r10                  # k count
    jz .Lvstore
    movq %r14, %r11
    leaq (%r15,%r9,8), %rax
.Lvk:
    vbroadcastsd (%r11), %ymm2
    vmulpd (%rax), %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq %r12, %r11
    addq %rbx, %rax
    decq %r10
    jnz .Lvk
.Lvstore:
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%r9,8)
    addq $4, %r9
    jmp .Lvloop
.Lsloop:
    cmpq %rsi, %r9
    jge .Lnext
    vmovsd (%r13,%r9,8), %xmm1
    movq %rdi, %r10
    subq %r8, %r10
    decq %r10
    jz .Lsstore
    movq %r14, %r11
    leaq (%r15,%r9,8), %rax
.Lsk:
    vmovsd (%r11), %xmm2
    vmulsd (%rax), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    addq %r12, %r11
    addq %rbx, %rax
    decq %r10
    jnz .Lsk
.Lsstore:
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%r9,8)
    incq %r9
    jmp .Lsloop
.Lnext:
    addq %rbx, %r13
    addq %rbx, %r15
    addq %r12, %r14
    addq $8, %r14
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
