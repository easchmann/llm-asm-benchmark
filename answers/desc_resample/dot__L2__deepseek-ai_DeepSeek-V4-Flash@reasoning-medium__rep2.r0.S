    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    movq %rdi, %rcx            # rcx = n (remaining count)
    xorl %eax, %eax            # i = 0 (index)
    vxorpd %ymm0, %ymm0, %ymm0 # accumulator vector = 0.0

.Lloop4:
    cmpq $4, %rcx
    jl .Lremainder
    vmovupd (%rsi,%rax,8), %ymm1   # load 4 doubles from x
    vmovupd (%rdx,%rax,8), %ymm2   # load 4 doubles from y
    vmulpd %ymm1, %ymm2, %ymm3     # multiply element-wise
    vaddpd %ymm0, %ymm3, %ymm0     # accumulate
    addq $4, %rax
    subq $4, %rcx
    jmp .Lloop4

.Lremainder:
    # Reduce the 4-element vector sum to a scalar in xmm5
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits (elements 2 and 3)
    vaddpd %xmm0, %xmm1, %xmm2      # xmm2[0] = acc[0]+acc[2], xmm2[1] = acc[1]+acc[3]
    vhaddpd %xmm2, %xmm2, %xmm3     # horizontal add: both lanes = total sum
    vmovsd %xmm3, %xmm5             # scalar sum in xmm5

    testq %rcx, %rcx
    jz .Ldone

.Lrem_loop:
    # Handle remaining 1-3 elements scalar-ly
    vmovsd (%rsi,%rax,8), %xmm1
    vmulsd (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm5
    incq %rax
    decq %rcx
    jnz .Lrem_loop

.Ldone:
    vzeroupper                     # avoid SSE/AVX transition penalties
    vmovsd %xmm5, %xmm0            # return value in xmm0
    ret
