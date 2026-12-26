    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # System V: n in %rdi, x in %rsi
    # We'll use AVX2 for 4-way unrolling (ymm = 4 doubles)
    xorl %ecx, %ecx              # i = 0
    vxorpd %ymm0, %ymm0, %ymm0   # acc = 0 (4 doubles)
    
    # We'll process 4 elements at a time while possible
    movq %rdi, %rax
    andq $-4, %rax               # count of elements in groups of 4
    je .Ltail                    # if less than 4, skip loop
    
    .align 16
.Lloop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    cmpq %rax, %rcx
    jne .Lloop
    
    # Combine the 4 lanes
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovsd %xmm0, %xmm0, %xmm0   # upper half zero, lower has sum (but we keep in xmm0)
    
.Ltail:
    # Handle remaining elements (0-3)
    cmpq %rdi, %rcx
    jge .Ldone
    
    # scalar loop for remaining
    vxorpd %xmm1, %xmm1, %xmm1   # scalar sum
    .align 16
.Ltail_loop:
    movsd (%rsi,%rcx,8), %xmm2
    vmulsd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rcx
    cmpq %rdi, %rcx
    jl .Ltail_loop
    
    # Combine scalar sum with vector sum (if any)
    # We have: xmm0 holds sum from vector part (if any), xmm1 holds scalar sum
    # If vector part was empty, xmm0 is zero (from earlier vxorpd)
    vaddsd %xmm1, %xmm0, %xmm0
    jmp .Lsqrt
    
.Ldone:
    # If no tail, xmm0 already has sum
    # (if we did vector loop, sum is in xmm0; if no vector loop, sum is zero)
    
.Lsqrt:
    # Now xmm0 contains sum of squares
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret
    .size nrm2,.-nrm2
