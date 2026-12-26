.text
.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x pointer, rdx = y pointer
    # Return result in xmm0
    
    vxorpd %ymm0, %ymm0, %ymm0      # Vector accumulator
    xorpd %xmm1, %xmm1              # Scalar accumulator for remainder
    
    xor %rax, %rax                  # Index counter
    mov %rdi, %rcx
    shr $2, %rcx                    # rcx = n / 4 (number of 4-element chunks)
    
    test %rcx, %rcx
    jz scalar_part
    
vector_loop:
    vmovupd (%rsi, %rax, 8), %ymm2  # Load 4 x values
    vmovupd (%rdx, %rax, 8), %ymm3  # Load 4 y values
    vmulpd %ymm3, %ymm2, %ymm2      # Multiply element-wise
    vaddpd %ymm2, %ymm0, %ymm0      # Accumulate in ymm0
    add $4, %rax
    dec %rcx
    jnz vector_loop
    
scalar_part:
    mov %rdi, %rcx
    and $3, %rcx                    # rcx = n % 4 (remaining elements)
    test %rcx, %rcx
    jz finish
    
scalar_loop:
    movsd (%rsi, %rax, 8), %xmm2    # Load x[i]
    movsd (%rdx, %rax, 8), %xmm3    # Load y[i]
    mulsd %xmm3, %xmm2              # Multiply
    addsd %xmm2, %xmm1              # Accumulate in xmm1
    inc %rax
    dec %rcx
    jnz scalar_loop
    
finish:
    # Horizontal sum: reduce 4 doubles in ymm0 to single value in xmm0
    vextractf128 $1, %ymm0, %xmm2   # Extract high 128-bit of ymm0
    vaddpd %xmm2, %xmm0, %xmm0      # Add: xmm0 = [a+c, b+d]
    
    # Sum the two 64-bit values in xmm0
    vpermilpd $1, %xmm0, %xmm2      # Permute to get [b+d, a+c]
    addsd %xmm2, %xmm0              # xmm0[0] = (a+c) + (b+d)
    
    # Add scalar remainder accumulator
    addsd %xmm1, %xmm0
    
    vzeroupper
    ret
