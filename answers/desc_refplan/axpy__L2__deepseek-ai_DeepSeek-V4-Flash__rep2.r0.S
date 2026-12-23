.text
.globl axpy
axpy:
    # System V: n = rdi, x = rsi, y = rdx, a = xmm0
    xorl %ecx, %ecx              # i = 0
    leaq -1(%rdi), %rax
    shrq $6, %rax                # n / 4 (integer division), rounded down
    shlq $2, %rax                # rax = n & ~3 (multiple of 4)

    vbroadcastsd %xmm0, %ymm0    # ymm0 = [a,a,a,a]

    testq %rax, %rax
    je .scalar_loop

    .vector_loop:
        cmpq %rax, %rcx
        jge .scalar_loop

        vmovupd (%rsi,%rcx,8), %ymm1   # load x[i..i+3]
        vmulpd  %ymm0, %ymm1, %ymm1     # a * x[i..i+3]
        vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1  # + y[i..i+3]
        vmovupd %ymm1, (%rdx,%rcx,8)   # store back

        addq $4, %rcx
        jmp .vector_loop

    .scalar_loop:
        cmpq %rdi, %rcx
        jge .done

        vmovsd (%rsi,%rcx,8), %xmm1    # load x[i]
        vmulsd %xmm0, %xmm1, %xmm1     # a * x[i]
        vaddsd (%rdx,%rcx,8), %xmm1, %xmm1  # + y[i]
        vmovsd %xmm1, (%rdx,%rcx,8)

        incq %rcx
        jmp .scalar_loop

    .done:
        vzeroupper
        ret
