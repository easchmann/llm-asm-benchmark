    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a

    # Broadcast a to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # rax = n & -4  (round n down to multiple of 4 for vector loop)
    movq %rdi, %rax
    andq $-4, %rax

    # Vector loop: process 4 doubles at a time
    xorq %rcx, %rcx          # i = 0
    cmpq %rax, %rcx
    jae 2f                   # if i >= n_vec, skip vector loop

1:  # vector loop body
    vmovupd (%rsi,%rcx,8), %ymm1   # load x[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1     # a * x[i..i+3]
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1  # + y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)   # store back to y[i..i+3]

    addq $4, %rcx
    cmpq %rax, %rcx
    jb 1b

2:  # scalar loop: handle remaining elements
    cmpq %rdi, %rcx
    jae 3f

    # Scalar body: use VEX-encoded scalar forms
    vmovsd (%rsi,%rcx,8), %xmm1    # load x[i]
    vmulsd %xmm0, %xmm1, %xmm1     # a * x[i]
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1  # + y[i]
    vmovsd %xmm1, (%rdx,%rcx,8)    # store back

    incq %rcx
    jmp 2b

3:  # done
    vzeroupper
    ret
    .size axpy, .-axpy
