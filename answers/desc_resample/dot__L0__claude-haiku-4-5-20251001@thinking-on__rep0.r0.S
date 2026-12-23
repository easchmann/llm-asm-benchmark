.text
.globl dot

dot:
    # rdi = n (number of elements)
    # rsi = x (pointer to x array)
    # rdx = y (pointer to y array)
    # Return value in xmm0
    
    xorpd %xmm0, %xmm0      # accumulator = 0.0
    
    cmp $4, %rdi
    jl scalar_loop          # if n < 4, skip vector loop
    
    # Process 4 doubles at a time using AVX2
    vxorpd %ymm0, %ymm0, %ymm0
    mov %rdi, %rcx
    shr $2, %rcx            # rcx = n / 4
    
vector_loop:
    vmovupd (%rsi), %ymm1   # load x[i:i+4]
    vmovupd (%rdx), %ymm2   # load y[i:i+4]
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $32, %rsi           # advance by 4 * 8 bytes
    add $32, %rdx
    dec %rcx
    jnz vector_loop
    
    # Horizontal sum of 4 elements in ymm0
    vextractf128 $1, %ymm0, %xmm1  # extract high 128 bits
    addpd %xmm1, %xmm0             # xmm0 = [a+c, b+d]
    movapd %xmm0, %xmm1
    shufpd $1, %xmm1, %xmm1        # xmm1 = [b+d, a+c]
    addsd %xmm1, %xmm0             # xmm0[0] = a+c + b+d
    
    and $3, %rdi            # rdi = n % 4 (remaining elements)
    jz done
    
scalar_loop:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz scalar_loop
    
done:
    ret
