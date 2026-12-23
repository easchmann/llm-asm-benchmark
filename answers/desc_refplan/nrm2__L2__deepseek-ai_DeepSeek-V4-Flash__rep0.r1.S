    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # vector sum accumulator: ymm0
    vxorpd %ymm0, %ymm0, %ymm0

    # rax = n & -4 (multiple of 4 less or equal n)
    mov %rdi, %rax
    and $-4, %rax

    # rcx = 0 (index i)
    xor %ecx, %ecx

    # Vector loop: while i < rax
    test %rax, %rax
    jz .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %ecx
    cmp %rax, %rcx
    jl .Lvector_loop

    # Reduce ymm0 to low lane xmm0
    # First: add upper 128 bits to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    # Now xmm0 has [a0+a2, a1+a3]
    # Next: swap the two doubles and add
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    # Now xmm0 has the final sum in the low double

.Lscalar_loop:
    # rcx is already the index after the vector part
    cmp %rdi, %rcx
    jge .Ldone

.Lscalar_iter:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    cmp %rdi, %rcx
    jl .Lscalar_iter

.Ldone:
    sqrtsd %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
