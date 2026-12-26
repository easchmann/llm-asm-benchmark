.globl dot
.type dot, @function
dot:
    # rdi = n (number of elements)
    # rsi = x (pointer to first element)
    # rdx = y (pointer to first element)
    # Return value in xmm0
    
    # Handle n <= 0
    cmp $0, %rdi
    jle .Lzero
    
    # Initialize 4 accumulators to 0 for unrolling
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    
    # Calculate number of 16-element chunks
    mov %rdi, %rax              # rax = n
    shr $4, %rax                # rax = n / 16
    
.Lloop16:
    test %rax, %rax
    jz .Lafter16
    
    # Process 4 elements for accumulator 0
    vmovupd 0(%rsi), %ymm4
    vmovupd 0(%rdx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    
    # Process 4 elements for accumulator 1
    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    
    # Process 4 elements for accumulator 2
    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    
    # Process 4 elements for accumulator 3
    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    
    # Move to next 16 elements
    add $128, %rsi
    add $128, %rdx
    dec %rax
    jmp .Lloop16
    
.Lafter16:
    # Sum all 4 accumulators into ymm0
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    # Calculate number of remaining elements
    mov %rdi, %rax
    and $15, %rax               # rax = n % 16
    
.Lloop4:
    cmp $4, %rax
    jl .Lloop1
    
    # Process 4 elements
    vmovupd 0(%rsi), %ymm1
    vmovupd 0(%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Move to next 4 elements
    add $32, %rsi
    add $32, %rdx
    sub $4, %rax
    jmp .Lloop4
    
.Lloop1:
    test %rax, %rax
    jz .Lsumhorizontal
    
    # Process 1 element
    movsd 0(%rsi), %xmm1
    movsd 0(%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Move to next element
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jmp .Lloop1
    
.Lsumhorizontal:
    # Sum the 4 doubles in ymm0 horizontally
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0
    
    # Now xmm0 contains 2 doubles, sum them together
    movapd %xmm0, %xmm1
    psrldq $8, %xmm1
    addsd %xmm1, %xmm0
    
    ret
    
.Lzero:
    xorpd %xmm0, %xmm0
    ret

.size dot, .-dot
