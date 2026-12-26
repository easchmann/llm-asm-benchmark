.globl scal
.type scal, @function
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar, double)
    # rdx = x (pointer to array of doubles)
    
    # Check if we have at least 4 elements
    cmp $4, %rdi
    jl .Lprocess_small
    
    # Broadcast scalar a to all 4 elements of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Process 4 elements at a time using AVX2
    mov %rdi, %rax
    shr $2, %rax
    
.Lloop_avx2:
    vmovupd (%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    
    add $32, %rdx
    dec %rax
    jnz .Lloop_avx2
    
    # Handle remainder (0-3 elements)
    and $3, %rdi
    jz .Ldone
    
.Lprocess_small:
    cmp $2, %rdi
    jl .Lprocess_1
    
    # Process 2 elements
    vmovupd (%rdx), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%rdx)
    
    add $16, %rdx
    sub $2, %rdi
    jz .Ldone
    
.Lprocess_1:
    # Process 1 element
    movsd (%rdx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)
    
.Ldone:
    ret
