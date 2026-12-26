    .text
    .globl dot
    .type dot, @function

dot:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    
    # Arguments:
    # rdi = n, rsi = x, rdx = y
    
    # Compute number of full AVX2 iterations (4 doubles each)
    movq %rdi, %rax
    shrq $2, %rax           # rax = n / 4
    movq %rdi, %rbp
    andq $3, %rbp           # rbp = n % 4 (remainder)
    
    # Zero the accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Check if we have any full vector iterations
    testq %rax, %rax
    jz .Lremainder
    
    # Main vectorized loop (process 4 doubles at a time)
    xorl %ecx, %ecx         # loop counter
.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    decq %rax
    jnz .Lvector_loop
    
    # Horizontal sum of accumulator (ymm0)
    vextractf128 $1, %ymm0, %xmm1    # high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0       # low + high
    vmovddup %xmm0, %xmm1            # duplicate element 0
    vaddsd %xmm1, %xmm0, %xmm0       # add element 0 + element 1
    
    # Scalar remainder loop
.Lremainder:
    testq %rbp, %rbp
    jz .Ldone
    xorl %eax, %eax         # loop index
.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    decq %rbp
    jnz .Lscalar_loop
    
.Ldone:
    # Result is already in xmm0 (lower 64 bits of ymm0)
    vzeroupper              # clear upper bits of ymm registers for cleanliness
    
    # Restore callee-saved registers
    popq %rbp
    popq %rbx
    ret
    
.size dot, .-dot
