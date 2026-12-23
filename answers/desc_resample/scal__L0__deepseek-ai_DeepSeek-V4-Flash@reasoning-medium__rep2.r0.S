    .text
    .globl scal
    .type scal, @function
scal:
    // rdi = n, xmm0 = a, rdx = x
    vbroadcastsd %xmm0, %ymm1
    xorl %eax, %eax
    movq %rdi, %rcx
    shrq $2, %rcx
    testq %rcx, %rcx
    je .Lremainder
.Lloop:
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq $4, %rax
    decq %rcx
    jne .Lloop
.Lremainder:
    movq %rdi, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    je .Ldone
.Lremloop:
    vmovsd (%rdx,%rax,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx,%rax,8)
    incq %rax
    decq %rcx
    jne .Lremloop
.Ldone:
    vzeroupper
    ret
.size scal, .-scal
