.globl nrm2
.text

nrm2:
    # Input: rdi = n, rsi = x
    # Returns: xmm0 = sqrt(sum(x[i]^2))
    
    # Save callee-saved registers we use
    pushq %rbx
    pushq %rbp
    
    # Copy n to rbp for loop control
    movq %rdi, %rbp
    
    # Initialize vector accumulator to 0
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Compute n4 = n & ~3 (round down to multiple of 4)
    movq %rbp, %rax
    andq $-4, %rax          # rax = n4
    
    # Main loop: process 4 elements at a time
    xorl %ecx, %ecx         # i = 0
    cmpq %rax, %rcx
    jge loop_done           # if i >= n4, skip
    
loop4:
    # Load 4 doubles, square, accumulate
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    addq $4, %rcx
    cmpq %rax, %rcx
    jl loop4
    
loop_done:
    # Reduce vector accumulator to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0     # combine 128-bit halves
    
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0     # low 64-bit = sum of all 4 lanes
    
    # Handle tail (remaining 0-3 elements)
    movq %rbp, %rax
    andq $-4, %rax          # rax = n4 again
    movq %rax, %rcx         # i = n4
    
    cmpq %rbp, %rcx
    jge tail_done
    
tail_loop:
    vmovsd (%rsi, %rcx, 8), %xmm2
    vmulsd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    
    incq %rcx
    cmpq %rbp, %rcx
    jl tail_loop
    
tail_done:
    # Compute square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    # Restore callee-saved registers
    popq %rbp
    popq %rbx
    
    # vzeroupper to avoid AVX-SSE transition penalty
    vzeroupper
    
    ret
