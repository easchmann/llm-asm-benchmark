    .text
    .globl scal
    .type scal, @function
scal:
    # n in rdi, a in xmm0, x in rdx
    vbroadcastsd %xmm0, %ymm1       # ymm1 = [a, a, a, a]

    movq %rdi, %rax                 # copy n
    shrq $2, %rax                   # vector count = n / 4
    xorl %ecx, %ecx                 # element index i = 0

    testq %rax, %rax
    je .Ltail                       # if n < 4, skip vector loop

.Lloop:
    vmovupd (%rdx,%rcx,8), %ymm2    # load 4 doubles
    vmulpd %ymm1, %ymm2, %ymm2      # multiply by a
    vmovupd %ymm2, (%rdx,%rcx,8)    # store result
    addq $4, %rcx                   # i += 4
    decq %rax
    jne .Lloop

.Ltail:
    movq %rdi, %rax
    andq $3, %rax                   # remaining = n % 4
    jz .Ldone                       # done if zero

.Ltail_loop:
    movsd (%rdx,%rcx,8), %xmm2      # load one double
    mulsd %xmm0, %xmm2              # multiply by a
    movsd %xmm2, (%rdx,%rcx,8)      # store
    incq %rcx
    decq %rax
    jne .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
