.globl nrm2
.text
nrm2:
    # Input: n (%rdi), x (%rsi)
    movq %rdi, %r10          # save n
    movq %rsi, %r11          # save x base pointer
    
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator
    vxorpd %xmm1, %xmm1, %xmm1    # scalar accumulator
    
    # n_vec4 = n >> 2
    movq %r10, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz .Lremainder_start
    
    movq %rax, %rcx
    xorl %eax, %eax
    
.Lvector_loop:
    vmovupd (%r11,%rax,8), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $4, %rax
    decq %rcx
    jnz .Lvector_loop
    
    # Horizontal reduction: sum all 4 lanes
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0   # [a0+a2, a1+a3]
    vpermilpd $1, %xmm0, %xmm2   # [a1+a3, a0+a2]
    vaddsd %xmm2, %xmm0, %xmm0   # scalar = (a0+a2)+(a1+a3)
    
    # Add to scalar sum
    vaddsd %xmm0, %xmm1, %xmm1
    
.Lremainder_start:
    movq %r10, %rax
    andq $3, %rax                  # rem = n & 3
    
    movq %r10, %rcx
    andq $-4, %rcx                 # offset = 4*floor(n/4)
    
    # Process 2 doubles if rem >= 2
    cmpq $2, %rax
    jl .Lscalar_only
    
    vmovupd (%r11,%rcx,8), %xmm2
    vmulpd %xmm2, %xmm2, %xmm2
    # Add both lanes to scalar sum
    vpermilpd $1, %xmm2, %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    addq $2, %rcx
    subq $2, %rax
    
.Lscalar_only:
    testq %rax, %rax
    jz .Lfinal_sum
    
    movsd (%r11,%rcx,8), %xmm2
    mulsd %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    
.Lfinal_sum:
    sqrtsd %xmm1, %xmm0
    ret
