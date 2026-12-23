    .text
    .globl dot
    .type dot, @function
dot:
    # Arguments: rdi = n, rsi = x, rdx = y
    # Returns: xmm0 = dot product
    vxorpd %ymm0, %ymm0, %ymm0      # zero accumulator (ymm0)
    testq %rdi, %rdi
    jle .Ldone                      # if n <= 0, return 0.0 (though n >= 1)

    xorq %rcx, %rcx                 # index = 0
    movq %rdi, %rax
    shrq $2, %rax                   # vector iterations = n / 4
    jz .Lscalar                     # if less than 4 elements, skip vector loop

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1    # load 4 doubles from x
    vmovupd (%rdx,%rcx,8), %ymm2    # load 4 doubles from y
    vmulpd %ymm2, %ymm1, %ymm1      # ymm1 = x[i..i+3] * y[i..i+3]
    vaddpd %ymm1, %ymm0, %ymm0      # accumulate
    addq $4, %rcx
    decq %rax
    jnz .Lvector_loop

    # Horizontal sum of ymm0 (4 doubles) into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1
    vaddpd %xmm0, %xmm1, %xmm0      # pairwise sums: xmm0 = [v0+v2, v1+v3]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = total sum

.Lscalar:
    movq %rdi, %rax
    andq $3, %rax                   # remainder = n % 4
    jz .Ldone

.Lscalar_loop:
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    decq %rax
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
