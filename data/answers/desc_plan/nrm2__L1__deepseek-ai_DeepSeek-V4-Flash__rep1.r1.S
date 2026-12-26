.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    xorps %xmm3, %xmm3          # scalar remainder accumulator = 0
    
    # Compute vec_count = n / 4 and rem = n % 4
    movq %rdi, %rcx             # rcx = n
    shrq $2, %rcx               # vec_count = n / 4
    andq $3, %rdi               # rem = n % 4 (now in rdi)
    
    testq %rcx, %rcx
    jz .Lscalar_only            # if no vector iterations, skip
    
    vxorpd %ymm2, %ymm2, %ymm2  # zero vector accumulator
    
    # Vector loop processing 4 doubles at a time
    xorl %eax, %eax             # offset = 0
.Lvector_loop:
    vmovupd (%rsi,%rax), %ymm0
    vmulpd %ymm0, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $32, %rax
    decq %rcx
    jnz .Lvector_loop
    
    # Horizontal sum of ymm2 into xmm0
    vextractf128 $1, %ymm2, %xmm1
    vaddpd %xmm1, %xmm2, %xmm0   # xmm0 = lower + upper halves
    # Now xmm0 has two sums: [sum_lo, sum_hi]
    vhaddpd %xmm0, %xmm0, %xmm0  # sum across lanes
    # xmm0 now contains the total sum from vector loop in low 64 bits
    
    jmp .Lcombine

.Lscalar_only:
    # If rem == 0 and no vector loop, result = 0
    testq %rdi, %rdi
    jz .Lreturn_zero
    # Otherwise, xmm0 should be 0 for scalar only path
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %eax, %eax             # offset = 0

.Lcombine:
    # Process scalar remainder (rdi = rem, 0..3)
    testq %rdi, %rdi
    jz .Lsqrt
    
    # Pointer to start of remainder: rsi + vec_count*32
    leaq (%rsi,%rax,1), %rsi    # rax holds offset from vector loop (or 0 if skipped)
    
    # Handle remainder elements: 1, 2, or 3
    cmpq $1, %rdi
    je .Lrem1
    cmpq $2, %rdi
    je .Lrem2
    cmpq $3, %rdi
    je .Lrem3
    
.Lrem3:
    movsd (%rsi), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    addq $8, %rsi
.Lrem2:
    movsd (%rsi), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    addq $8, %rsi
.Lrem1:
    movsd (%rsi), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3

.Lsqrt:
    addsd %xmm3, %xmm0          # add scalar remainder to vector sum
    sqrtsd %xmm0, %xmm0         # return sqrt(s)
    ret

.Lreturn_zero:
    xorps %xmm0, %xmm0
    ret
.size nrm2, .-nrm2
