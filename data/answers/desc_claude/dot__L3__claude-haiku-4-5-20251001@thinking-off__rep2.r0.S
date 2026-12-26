.globl dot

.text
.align 16
dot:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # rdx = y (pointer to double array)
    # Returns in xmm0 as a double
    
    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0
    
    # Handle case where n <= 0 (shouldn't happen per spec, but be safe)
    cmp $0, %rdi
    jle .done
    
    # Use AVX2 for vectorized computation when possible
    # Process 4 doubles at a time with AVX (256-bit = 4 * 64-bit doubles)
    mov %rdi, %rcx        # rcx = n
    xor %rax, %rax        # rax = index counter
    
    # Initialize accumulators for 4 parallel sums
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = accumulator for 4 products
    
    # Calculate how many complete chunks of 4 we can process
    mov %rcx, %r8
    shr $2, %r8           # r8 = n / 4 (number of complete 4-element chunks)
    
    cmp $0, %r8
    je .handle_remainder
    
.loop_avx:
    # Load 4 doubles from x and y, compute products, add to accumulator
    vmovupd (%rsi, %rax, 8), %ymm1    # ymm1 = [x[i], x[i+1], x[i+2], x[i+3]]
    vmovupd (%rdx, %rax, 8), %ymm2    # ymm2 = [y[i], y[i+1], y[i+2], y[i+3]]
    vmulpd %ymm1, %ymm2, %ymm2        # ymm2 = element-wise products
    vaddpd %ymm2, %ymm0, %ymm0        # ymm0 += products
    
    add $4, %rax          # rax += 4
    dec %r8
    jnz .loop_avx
    
.handle_remainder:
    # Process remaining elements (0-3)
    mov %rcx, %r8
    and $3, %r8           # r8 = n % 4
    
    cmp $0, %r8
    je .sum_avx_result
    
.loop_scalar:
    # Process remaining elements one at a time
    movsd (%rsi, %rax, 8), %xmm1      # xmm1 = x[i]
    movsd (%rdx, %rax, 8), %xmm2      # xmm2 = y[i]
    mulsd %xmm2, %xmm1                # xmm1 = x[i] * y[i]
    addsd %xmm1, %xmm0                # xmm0 (scalar double) += product
    
    add $1, %rax
    dec %r8
    jnz .loop_scalar
    jmp .done
    
.sum_avx_result:
    # Horizontal sum of ymm0: sum all 4 doubles into xmm0
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = upper 128 bits of ymm0
    vaddpd %xmm0, %xmm1, %xmm1        # xmm1 = [x0+x2, x1+x3]
    vhaddpd %xmm1, %xmm1, %xmm1       # xmm1 = [sum, ?]
    movsd %xmm1, %xmm0                # xmm0 = final sum
    
.done:
    vzeroupper
    ret
