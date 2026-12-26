.globl dot

.text
.align 16
dot:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    # rdx = y (pointer to double array)
    # Returns in xmm0 as a double
    
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 for 4-way parallel accumulation
    vxorpd %xmm3, %xmm3, %xmm3   # xmm3 for scalar remainder
    
    cmp $0, %rdi
    jle .done
    
    mov %rdi, %rcx        # rcx = n
    xor %rax, %rax        # rax = byte offset counter
    
    # Calculate how many complete chunks of 4 we can process
    mov %rcx, %r8
    shr $2, %r8           # r8 = n / 4
    
    test %r8, %r8
    jz .handle_remainder
    
.loop_avx:
    vmovupd (%rsi, %rax, 1), %ymm1
    vmovupd (%rdx, %rax, 1), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    add $32, %rax
    dec %r8
    jnz .loop_avx
    
.handle_remainder:
    mov %rcx, %r8
    and $3, %r8
    
    test %r8, %r8
    jz .sum_avx_result
    
.loop_scalar:
    movsd (%rsi, %rax, 1), %xmm1
    movsd (%rdx, %rax, 1), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm3
    
    add $8, %rax
    dec %r8
    jnz .loop_scalar
    
.sum_avx_result:
    # Reduce ymm0 to a single scalar in xmm0
    vpermilpd $1, %ymm0, %ymm1        # Swap pairs: [y1, y0, y3, y2]
    vaddpd %ymm0, %ymm1, %ymm1        # [x0+x1, x1+x0, x2+x3, x3+x2]
    vextractf128 $1, %ymm1, %xmm2     # Extract upper 128 bits [x2+x3, x3+x2]
    vaddpd %xmm1, %xmm2, %xmm0        # Add lower and upper
    addsd %xmm3, %xmm0                # Add scalar remainder
    
.done:
    vzeroupper
    ret
