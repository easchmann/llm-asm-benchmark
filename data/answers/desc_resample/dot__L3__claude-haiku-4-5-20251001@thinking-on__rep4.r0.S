.globl dot
.text
dot:
    # rdi = n, rsi = x, rdx = y
    
    # Accumulator for the dot product
    vpxor %xmm0, %xmm0, %xmm0
    
    # Number of 4-element chunks
    mov %rdi, %rax
    shr $2, %rax
    test %rax, %rax
    jz .remainder
    
.loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    
    # Multiply elementwise
    vmulpd %ymm1, %ymm2, %ymm1
    
    # Horizontal sum: sum all 4 elements of ymm1 into xmm1[0]
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm2
    addsd %xmm2, %xmm1
    
    # Add to accumulator
    addsd %xmm1, %xmm0
    
    # Next chunk
    add $32, %rsi
    add $32, %rdx
    dec %rax
    jnz .loop
    
.remainder:
    # Number of remaining elements (0-3)
    and $3, %rdi
    jz .done
    
.r_loop:
    # Load one double from x and y
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    
    # Multiply
    vmulsd %xmm1, %xmm2, %xmm1
    
    # Add to accumulator
    addsd %xmm1, %xmm0
    
    # Next element
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .r_loop
    
.done:
    ret
