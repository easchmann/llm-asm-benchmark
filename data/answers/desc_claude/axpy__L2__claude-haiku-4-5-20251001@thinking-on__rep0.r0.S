.globl axpy
axpy:
    # rdi = n (long)
    # xmm0 = a (double, scalar)
    # rdx = x (const double *)
    # rcx = y (double *)
    
    test    %rdi, %rdi
    jle     .L_end
    
    # Broadcast scalar a to vector form [a, a, a, a]
    # First, create [a, a] in xmm0 by unpacking
    unpcklpd %xmm0, %xmm0
    
    # Insert into upper 128 bits of ymm0 to create [a, a, a, a]
    # After unpcklpd, xmm0 (lower 128 bits of ymm0) contains [a, a]
    # vinsertf128 $1 places xmm0 into the upper 128 bits
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    
    # Count full 4-element vectors (n / 4)
    mov     %rdi, %rax
    shr     $2, %rax
    
    test    %rax, %rax
    jz      .L_scalar_loop
    
.L_vector_loop:
    # Load 4 doubles from x and y
    vmovupd (%rdx), %ymm1
    vmovupd (%rcx), %ymm2
    
    # Fused multiply-add: y = a*x + y
    # vfmadd231pd: ymm2 = ymm0 * ymm1 + ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    
    # Store result back to y
    vmovupd %ymm2, (%rcx)
    
    # Advance pointers by 4 * 8 bytes
    add     $32, %rdx
    add     $32, %rcx
    dec     %rax
    jnz     .L_vector_loop
    
.L_scalar_loop:
    # Handle remaining elements (n % 4)
    mov     %rdi, %rax
    and     $3, %rax
    test    %rax, %rax
    jz      .L_end
    
.L_scalar_inner:
    movsd   (%rdx), %xmm1
    movsd   (%rcx), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx)
    
    add     $8, %rdx
    add     $8, %rcx
    dec     %rax
    jnz     .L_scalar_inner
    
.L_end:
    ret
