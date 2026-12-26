.text
.globl dot

dot:
    # rdi = n (number of elements)
    # rsi = x (pointer to x array)
    # rdx = y (pointer to y array)
    # return in xmm0
    
    # Check if n is 0
    test %rdi, %rdi
    jz .Lzero
    
    # Initialize accumulator for 4 doubles
    vxorpd %ymm0, %ymm0, %ymm0
    
    # Calculate number of 4-double chunks
    mov %rdi, %rcx
    shr $2, %rcx              # rcx = n // 4
    test %rcx, %rcx
    jz .Lno_chunks
    
    # Process 4-double chunks in a loop
    xor %rax, %rax            # element index
    
.Lchunk_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    
    # Multiply and accumulate
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Next chunk
    add $4, %rax
    sub $1, %rcx
    jnz .Lchunk_loop
    
.Lno_chunks:
    # Handle remainder elements (0-3)
    mov %rdi, %rcx
    and $3, %rcx              # rcx = n % 4
    test %rcx, %rcx
    jz .Lfinish
    
.Lremainder:
    # Load one element from each array
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    
    # Multiply
    mulsd %xmm2, %xmm1
    
    # Add to accumulator (low element of ymm0/xmm0)
    addsd %xmm1, %xmm0
    
    # Next element
    add $1, %rax
    sub $1, %rcx
    jnz .Lremainder
    
.Lfinish:
    # Sum all 4 elements in ymm0
    
    # Extract high 128 bits and add to low 128 bits
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0        # xmm0 = [sum0+sum2, sum1+sum3]
    
    # Shuffle high element to low and add
    movapd %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1     # xmm1 = [xmm0[1], xmm0[1]]
    addsd %xmm1, %xmm0        # xmm0[0] += xmm1[0]
    
    # Clear upper 128 bits of ymm registers
    vzeroupper
    ret
    
.Lzero:
    xorpd %xmm0, %xmm0
    ret
