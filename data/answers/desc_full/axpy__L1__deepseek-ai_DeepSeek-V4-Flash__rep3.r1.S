    .text
    .globl  axpy
    .type   axpy, @function

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    
    test    %rdi, %rdi
    jle     .Ldone
    
    # Vector loop processes 4 doubles at a time
    mov     %rdi, %rcx
    shr     $2, %rcx            # rcx = n/4
    jz      .Lscalar
    
    # Preserve original pointers
    push    %rsi
    push    %rdx
    
.Lvector_loop:
    vmovupd (%rsi), %ymm1       # load 4 x[i]
    vmovupd (%rdx), %ymm2       # load 4 y[i]
    vfmadd231pd %ymm1, %ymm0, %ymm2  # ymm2 = a*x[i] + y[i]
    vmovupd %ymm2, (%rdx)       # store back
    
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector_loop
    
    # Restore original pointers and advance to the vector-processed portion
    pop     %rdx
    pop     %rsi
    
    # Handle remainder
    mov     %rdi, %rcx
    and     $3, %rcx            # rcx = n % 4
    jz      .Ldone
    
    # Advance pointers to the remaining elements
    mov     %rdi, %rax
    and     $-4, %rax           # rax = (n/4)*4
    shl     $3, %rax            # rax = (n/4)*4*8 = bytes processed
    add     %rax, %rsi
    add     %rax, %rdx
    
.Lscalar:
    # Scalar loop for remaining 1-3 elements
    xor     %eax, %eax
.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm1
    movsd   (%rdx,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    movsd   %xmm2, (%rdx,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lscalar_loop
    
.Ldone:
    ret
    .size   axpy, .-axpy
