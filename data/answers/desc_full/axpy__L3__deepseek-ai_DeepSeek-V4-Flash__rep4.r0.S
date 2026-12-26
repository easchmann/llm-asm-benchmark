.globl axpy
.text

axpy:
    # System V calling convention:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    
    # Broadcast scalar a into all elements of ymm1
    vbroadcastsd %xmm0, %ymm1
    
    # Check if n is large enough for vectorization (at least 8 elements)
    cmp $8, %rdi
    jl .Lscalar_loop
    
    # Vectorized loop processing 8 doubles at a time
    xor %rax, %rax  # i = 0
.Lvector_loop:
    # Load 8 doubles from x and y
    vmovupd (%rsi, %rax, 8), %ymm2
    vmovupd (%rdx, %rax, 8), %ymm3
    
    # y[i..i+7] += a * x[i..i+7]
    vfmadd231pd %ymm1, %ymm2, %ymm3
    
    # Store back
    vmovupd %ymm3, (%rdx, %rax, 8)
    
    add $8, %rax
    sub $8, %rdi
    cmp $8, %rdi
    jge .Lvector_loop
    
    # Handle remaining elements (rdi is now 0..7)
    test %rdi, %rdi
    jz .Ldone
    
.Lscalar_loop:
    # Process remaining elements one at a time
    movsd (%rsi, %rax, 8), %xmm2   # load x[i]
    movsd (%rdx, %rax, 8), %xmm3   # load y[i]
    
    # y[i] += a * x[i]
    vfmadd231sd %xmm0, %xmm2, %xmm3
    
    movsd %xmm3, (%rdx, %rax, 8)   # store y[i]
    
    inc %rax
    dec %rdi
    jnz .Lscalar_loop
    
.Ldone:
    vzeroupper  # Clear upper bits of YMM registers before returning
    ret
