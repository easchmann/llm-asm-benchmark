.section .text
.globl dot

dot:
    # rdi = n (>= 1)
    # rsi = x
    # rdx = y
    # Return double in xmm0
    
    xorpd %xmm0, %xmm0
    
    cmp $4, %rdi
    jl .Lscalar_only
    
    # AVX2 vectorization for groups of 4 doubles
    vpxor %ymm0, %ymm0, %ymm0
    
    mov %rdi, %rax
    shr $2, %rax               # rax = n / 4
    
.Lvector_loop:
    vmovupd (%rsi), %ymm1      # Load 4 doubles from x
    vmovupd (%rdx), %ymm2      # Load 4 doubles from y
    vmulpd %ymm1, %ymm2, %ymm3 # Multiply element-wise
    vaddpd %ymm3, %ymm0, %ymm0 # Add to accumulator
    
    add $32, %rsi
    add $32, %rdx
    
    dec %rax
    jnz .Lvector_loop
    
    # Horizontal sum: reduce 4 doubles in ymm0 to 1 double in xmm0
    vextractf128 $1, %ymm0, %xmm1      # Extract upper 128 bits
    vaddpd %xmm0, %xmm1, %xmm0         # Add upper and lower pairs
    
    vpermilpd $0x1, %xmm0, %xmm1       # Swap the two elements
    vaddsd %xmm0, %xmm1, %xmm0         # Add lower elements
    
    # Process remaining elements (n % 4)
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    jz .Ldone
    
.Lremaining_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rax
    jnz .Lremaining_loop
    
    jmp .Ldone

.Lscalar_only:
    # For n < 4, use scalar operations
    xorpd %xmm0, %xmm0
    
.Lscalar_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rdi
    jnz .Lscalar_loop

.Ldone:
    ret
