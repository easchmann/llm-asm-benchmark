.globl nrm2
.text
nrm2:
    # rdi = n (number of elements)
    # rsi = x (pointer to array of doubles)
    # return value in xmm0
    
    # Handle n <= 0 (shouldn't happen per spec, but be safe)
    test    %rdi, %rdi
    jle     .L_return_zero
    
    # Use AVX2 to process 4 doubles at a time
    vxorpd  %ymm0, %ymm0, %ymm0    # sum accumulator (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1    # second sum accumulator (4 doubles)
    
    mov     %rdi, %rax              # rax = n
    shr     $3, %rax                # rax = n / 8 (process 8 doubles per iteration)
    
    test    %rax, %rax
    jz      .L_remainder
    
.L_loop_8:
    # Load 4 doubles from x
    vmovupd 0(%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    
    # Multiply by themselves and add to accumulators
    vmulpd  %ymm2, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    
    add     $64, %rsi               # move pointer by 8 doubles (64 bytes)
    dec     %rax
    jnz     .L_loop_8
    
.L_remainder:
    # Handle remaining elements (0-7)
    mov     %rdi, %rax
    and     $7, %rax                # rax = n % 8
    
    test    %rax, %rax
    jz      .L_finish
    
    # Process remaining elements one by one
    vxorpd  %xmm2, %xmm2, %xmm2    # scalar accumulator
    
.L_loop_1:
    vmovsd  0(%rsi), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    add     $8, %rsi
    dec     %rax
    jnz     .L_loop_1
    
    # Add scalar result to vector accumulator
    # Convert xmm2 to lower part of ymm2
    vaddsd  %xmm2, %xmm0, %xmm0
    
.L_finish:
    # Add the two 256-bit accumulators
    vaddpd  %ymm0, %ymm1, %ymm0
    
    # Horizontal sum of 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # Take square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    vzeroupper
    ret
    
.L_return_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret
