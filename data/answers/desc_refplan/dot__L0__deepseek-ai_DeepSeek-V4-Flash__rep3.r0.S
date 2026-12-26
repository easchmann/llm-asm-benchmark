    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n
    # rsi = x
    # rdx = y

    vxorpd %ymm0, %ymm0, %ymm0      # zero accumulator

    movq %rdi, %rax
    andq $-4, %rax                  # rax = n & ~3 (count of vector elements)

    xorq %rcx, %rcx                 # i = 0
    testq %rax, %rax
    je .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3]
    vmulpd (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop

    # reduce ymm0 to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Ldone
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
