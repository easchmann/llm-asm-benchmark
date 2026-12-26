.globl scal
scal:
    # rdi = n, xmm0 = a (scalar), rsi = x (pointer)
    
    test %rdi, %rdi
    jle .Ldone
    
    # Broadcast scalar to ymm0 for AVX2 operations
    vbroadcastsd %xmm0, %ymm0
    
    mov %rdi, %rcx        # rcx = n (remaining count)
    mov %rsi, %r8         # r8 = x (current pointer)
    
    # Process 4 doubles at a time with AVX2
.Lvector_loop:
    cmp $4, %rcx
    jl .Lscalar_loop
    
    vmulpd (%r8), %ymm0, %ymm1
    vmovupd %ymm1, (%r8)
    
    add $32, %r8          # 4 * 8 bytes
    sub $4, %rcx
    jmp .Lvector_loop
    
    # Handle remaining 0-3 elements with scalar operations
.Lscalar_loop:
    test %rcx, %rcx
    jz .Ldone
    
    movsd (%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r8)
    
    add $8, %r8
    dec %rcx
    jmp .Lscalar_loop
    
.Ldone:
    ret
