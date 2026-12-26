    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    # Initialize sum = 0.0 and loop counter i = 0
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rax, %rax

    # If n < 4, process all elements with scalar code
    mov %rdi, %r8
    sub $4, %r8          # r8 = n - 4
    js .Lscalar_start

    # Vector loop: accumulate 4 doubles per iteration
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0.0 (vector)

.Lvec_loop:
    cmp %r8, %rax
    ja .Lvec_done
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    jmp .Lvec_loop

.Lvec_done:
    # Horizontal reduction: sum the 4 doubles in ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1    # high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0       # low + high (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0      # sum the two doubles -> xmm0[0]

.Lscalar_start:
    # Process remaining elements (n % 4) with scalar code
    cmp %rdi, %rax
    jge .Ldone
.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rdx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    cmp %rdi, %rax
    jl .Lscalar_loop

.Ldone:
    vzeroupper                     # clear AVX state before returning
    ret
