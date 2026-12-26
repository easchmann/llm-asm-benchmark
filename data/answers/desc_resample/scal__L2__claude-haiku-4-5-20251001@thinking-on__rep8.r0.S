.text
.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar, as a double)
    # rsi = x (pointer to array)
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .Ldone
    
    # Broadcast scalar to ymm0 for AVX operations
    vbroadcastsd %xmm0, %ymm0
    
    # Process 4 doubles at a time if n >= 4
    cmp $4, %rdi
    jl .Lprocess_remainder
    
.Lloop_avx:
    # Load 4 doubles (32 bytes) - use unaligned load
    vmovupd (%rsi), %ymm1
    
    # Multiply by scalar (ymm0 contains 4 copies of a)
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store back - use unaligned store
    vmovupd %ymm1, (%rsi)
    
    # Move to next 4 elements
    add $32, %rsi
    sub $4, %rdi
    
    # Check if we have at least 4 more elements
    cmp $4, %rdi
    jge .Lloop_avx
    
.Lprocess_remainder:
    # Process remaining 1-3 elements
    test %rdi, %rdi
    jz .Ldone
    
    # For 1-3 elements, process one at a time using scalar operations
.Lloop_scalar:
    # Load one double
    movsd (%rsi), %xmm1
    
    # Multiply by scalar (xmm0 still contains the scalar)
    mulsd %xmm0, %xmm1
    
    # Store back
    movsd %xmm1, (%rsi)
    
    # Move to next element
    add $8, %rsi
    dec %rdi
    jnz .Lloop_scalar
    
.Ldone:
    ret
