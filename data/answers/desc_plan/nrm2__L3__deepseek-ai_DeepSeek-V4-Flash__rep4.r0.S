    .text
    .globl nrm2
nrm2:
    # rdi = n, rsi = x
    # Check for n == 0 (though spec says n >= 1, but safe)
    testq %rdi, %rdi
    jz .Lreturn_zero

    # Compute main_count = n / 4, remainder = n % 4
    movq %rdi, %rcx
    shrq $2, %rcx           # rcx = n / 4
    movq %rdi, %r9
    andq $3, %r9            # r9 = n % 4

    # Initialize accumulator to zero
    vxorpd %ymm0, %ymm0, %ymm0

    # If main_count == 0, skip vector loop
    testq %rcx, %rcx
    jz .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    addq $32, %rsi
    decq %rcx
    jnz .Lvector_loop

    # Horizontal reduce ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    # Process remainder (r9 = n % 4)
    testq %r9, %r9
    jz .Ldone

.Lscalar_iter:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    decq %r9
    jnz .Lscalar_iter

.Ldone:
    # Square root of sum
    sqrtsd %xmm0, %xmm0
    ret

.Lreturn_zero:
    # Shouldn’t happen per spec, but return 0.0
    vxorpd %xmm0, %xmm0, %xmm0
    ret
