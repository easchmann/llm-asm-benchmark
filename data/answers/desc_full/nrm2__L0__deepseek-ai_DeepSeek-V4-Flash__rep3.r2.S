    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    xorps %xmm0, %xmm0          # final accumulator
    
    # If n < 8, go directly to scalar
    cmp $8, %rdi
    jl .Lscalar_only

    # Main vectorized path (8-wide AVX2)
    mov %rdi, %rax
    and $-8, %rax               # 8-aligned count
    xor %ecx, %ecx
    vxorpd %ymm2, %ymm2, %ymm2
.Lvec8:
    vmovupd (%rsi,%rcx,8), %ymm3
    vmulpd %ymm3, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add $8, %rcx
    cmp %rax, %rcx
    jl .Lvec8

    # Reduce 8-wide vector to scalar in xmm0
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    
    # Handle remainder (n % 8)
    mov %rdi, %rax
    and $7, %rax
    test %rax, %rax
    jz .Lsqrt
    
    # Process remaining elements with scalar loop
    lea (%rsi,%rcx,8), %rsi
    mov %rax, %rdi
    xorps %xmm1, %xmm1
.Lremainder:
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    add $8, %rsi
    dec %rdi
    jnz .Lremainder
    vaddsd %xmm1, %xmm0, %xmm0
    jmp .Lsqrt

.Lscalar_only:
    # n < 8, pure scalar loop
    xorps %xmm1, %xmm1
    mov %rdi, %rcx
.Lscalar_loop:
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    add $8, %rsi
    dec %rcx
    jnz .Lscalar_loop
    vaddsd %xmm1, %xmm0, %xmm0

.Lsqrt:
    sqrtsd %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2
