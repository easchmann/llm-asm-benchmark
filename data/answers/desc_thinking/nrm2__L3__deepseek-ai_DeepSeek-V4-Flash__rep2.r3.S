    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    xorpd %xmm0, %xmm0          # scalar accumulator for tail

    cmpq $4, %rdi
    jl .L_scalar_only

    # main vectorized loop (4 doubles at a time)
    movq %rdi, %rcx
    andq $-4, %rcx              # rcx = n & ~3
    vxorpd %ymm0, %ymm0, %ymm0  # ymm0 = 0

.L_vec_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    subq $4, %rcx
    jnz .L_vec_loop

    # horizontal sum: ymm0 = [a,b,c,d]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c,d]
    vaddpd %xmm0, %xmm1, %xmm0      # xmm0 = [a+c, b+d]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = (a+c)+(b+d)

    # handle tail (n % 4)
    movq %rdi, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .L_sqrt

.L_scalar_tail:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    decq %rax
    jnz .L_scalar_tail
    jmp .L_sqrt

.L_scalar_only:
    movq %rdi, %rax            # n elements to process
.L_scalar_loop:
    testq %rax, %rax
    jz .L_sqrt
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    decq %rax
    jmp .L_scalar_loop

.L_sqrt:
    sqrtsd %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
