.text
.globl axpy
.type axpy, @function

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    test %rdi, %rdi
    jle .Ldone              # if n <= 0, return

    xor %eax, %eax          # i = 0
    mov %rdi, %rcx
    shr $2, %rcx            # rcx = n / 4
    je .Lskip_vector        # if n < 4, skip vector loop

    vbroadcastsd %xmm0, %ymm1   # ymm1 = [a, a, a, a]

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm2   # load x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm3   # load y[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm2    # ymm2 = a * x[i..i+3]
    vaddpd  %ymm3, %ymm2, %ymm3    # ymm3 = y[i..i+3] + a*x[i..i+3]
    vmovupd %ymm3, (%rdx,%rax,8)   # store back
    add $4, %rax
    dec %rcx
    jnz .Lvector_loop

.Lskip_vector:
    mov %rdi, %rcx
    and $3, %rcx            # rcx = n % 4
    jz .Ldone

.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm2   # x[i]
    vmulsd  %xmm0, %xmm2, %xmm2    # xmm2 = a * x[i]
    vmovsd  (%rdx,%rax,8), %xmm3   # y[i]
    vaddsd  %xmm3, %xmm2, %xmm3    # xmm3 = y[i] + a*x[i]
    vmovsd  %xmm3, (%rdx,%rax,8)   # store
    inc %rax
    dec %rcx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
