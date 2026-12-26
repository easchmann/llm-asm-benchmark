.globl dot

dot:
    xorpd %xmm0, %xmm0        # xmm0 = 0 (accumulator)
    
    cmp $4, %rdi
    jl .scalar_start
    
    # Vector processing (process 4 doubles at a time)
    vpxor %ymm1, %ymm1, %ymm1  # ymm1 = 0 (vector accumulator)
    mov %rdi, %rax
    shr $2, %rax              # rax = n / 4 (number of 4-element chunks)
    
.vector_loop:
    vmovupd (%rsi), %ymm2      # ymm2 = x[i:i+4]
    vmovupd (%rdx), %ymm3      # ymm3 = y[i:i+4]
    vmulpd %ymm3, %ymm2, %ymm2  # ymm2 *= ymm3
    vaddpd %ymm2, %ymm1, %ymm1  # ymm1 += ymm2
    
    add $32, %rsi              # Advance x pointer by 4*8 bytes
    add $32, %rdx              # Advance y pointer by 4*8 bytes
    dec %rax
    jnz .vector_loop
    
    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm1, %xmm2  # xmm2 = high 128 bits of ymm1
    vaddpd %xmm2, %xmm1, %xmm1  # xmm1 += xmm2
    haddpd %xmm1, %xmm1        # Horizontal add within xmm1
    movsd %xmm1, %xmm0         # Move result to xmm0
    
    # Handle remaining elements (0-3)
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    jz .done
    
.scalar_start:
    mov %rdi, %rax
    
.scalar_loop:
    movsd (%rsi), %xmm1        # Load x[i]
    movsd (%rdx), %xmm2        # Load y[i]
    mulsd %xmm2, %xmm1         # x[i] *= y[i]
    addsd %xmm1, %xmm0         # Accumulate in xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .scalar_loop
    
.done:
    vzeroupper                 # Clear high 128 bits of YMM registers
    ret
