    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq %rbx
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rcx, %r10            # Bi pointer
    leaq (,%rsi,8), %rcx       # row bytes of B
    leaq (,%rdi,8), %r15       # row bytes of A
    vbroadcastsd %xmm0, %ymm3  # alpha
    xorl %r8d, %r8d            # i
.Li:
    cmpq %rdi, %r8
    jge .Ldone
    leaq 1(%r8), %r9           # k = i+1
    leaq (%r10,%rcx), %r13     # Bk pointer
    movq %r9, %r14
    imulq %rdi, %r14
    addq %r8, %r14
    leaq (%rdx,%r14,8), %r14   # &A[k*m+i]
.Lk:
    cmpq %rdi, %r9
    jge .Lscale
    vbroadcastsd (%r14), %ymm1
    xorl %ebx, %ebx
.Lj4:
    leaq 4(%rbx), %rax
    cmpq %rsi, %rax
    jg .Lj1
    vmovupd (%r13,%rbx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%r10,%rbx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rbx,8)
    movq %rax, %rbx
    jmp .Lj4
.Lj1:
    cmpq %rsi, %rbx
    jge .Lnextk
    vmovsd (%r13,%rbx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%r10,%rbx,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r10,%rbx,8)
    incq %rbx
    jmp .Lj1
.Lnextk:
    addq %r15, %r14
    addq %rcx, %r13
    incq %r9
    jmp .Lk
.Lscale:
    xorl %ebx, %ebx
.Ls4:
    leaq 4(%rbx), %rax
    cmpq %rsi, %rax
    jg .Ls1
    vmulpd (%r10,%rbx,8), %ymm3, %ymm2
    vmovupd %ymm2, (%r10,%rbx,8)
    movq %rax, %rbx
    jmp .Ls4
.Ls1:
    cmpq %rsi, %rbx
    jge .Lnexti
    vmulsd (%r10,%rbx,8), %xmm0, %xmm2
    vmovsd %xmm2, (%r10,%rbx,8)
    incq %rbx
    jmp .Ls1
.Lnexti:
    addq %rcx, %r10
    incq %r8
    jmp .Li
.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
