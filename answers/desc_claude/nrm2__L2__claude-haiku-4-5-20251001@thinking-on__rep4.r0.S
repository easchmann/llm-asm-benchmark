.globl nrm2
.text
nrm2:
    # rdi = n (number of elements)
    # rsi = pointer to x (array of doubles)
    # Return: xmm0 = sqrt(sum of x[i]^2)
    
    test %rdi, %rdi
    jle .return_zero
    
    cmp $1, %rdi
    je .single_element
    
    cmp $4, %rdi
    jl .sse2_path
    
    # AVX2 path for n >= 4
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator = 0
    
    mov %rdi, %rax
    shr $2, %rax                     # rax = n / 4
    mov %rsi, %rcx                   # rcx = pointer to x
    
.avx2_loop:
    vmovupd (%rcx), %ymm1            # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1       # square each
    vaddpd %ymm1, %ymm0, %ymm0       # accumulate
    
    add $32, %rcx                    # advance by 4 doubles (32 bytes)
    dec %rax
    jnz .avx2_loop
    
    # Handle remaining 0-3 elements
    mov %rdi, %rax
    and $3, %rax                     # rax = n % 4
    
    # Convert ymm0 to xmm0 by summing high and low 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    
    test %rax, %rax
    jz .final_horizontal_sum
    
    cmp $2, %rax
    jl .avx2_last_1
    
    # 2 or 3 remaining elements
    movupd (%rcx), %xmm1
    mulpd %xmm1, %xmm1
    addpd %xmm1, %xmm0
    
    cmp $3, %rax
    jne .final_horizontal_sum
    
    # 1 more element
    movsd 16(%rcx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    jmp .final_horizontal_sum
    
.avx2_last_1:
    # 1 remaining element
    movsd (%rcx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    jmp .final_horizontal_sum
    
.sse2_path:
    xorpd %xmm0, %xmm0              # accumulator = 0
    
    mov %rdi, %rax
    shr $1, %rax                     # rax = n / 2
    mov %rsi, %rcx                   # rcx = pointer to x
    
.sse2_loop:
    movupd (%rcx), %xmm1             # load 2 doubles
    mulpd %xmm1, %xmm1              # square each
    addpd %xmm1, %xmm0              # accumulate
    
    add $16, %rcx                    # advance by 2 doubles (16 bytes)
    dec %rax
    jnz .sse2_loop
    
    # Handle odd element if n is odd
    test $1, %rdi
    jz .final_horizontal_sum
    
    movsd (%rcx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
.final_horizontal_sum:
    # Horizontal sum: add the two doubles in xmm0
    # xmm0 = [a, b] -> xmm0[0] = a + b
    movapd %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           # xmm1[0] = xmm1[1] (the second double)
    addsd %xmm1, %xmm0              # xmm0[0] = xmm0[0] + xmm1[0]
    
    sqrtsd %xmm0, %xmm0
    ret
    
.single_element:
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm0
    sqrtsd %xmm0, %xmm0
    ret
    
.return_zero:
    xorpd %xmm0, %xmm0
    ret
