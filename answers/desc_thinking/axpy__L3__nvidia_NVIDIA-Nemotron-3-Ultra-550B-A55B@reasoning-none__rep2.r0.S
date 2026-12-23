.text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)
    
    testq %rdi, %rdi
    jle .Ldone
    
    vmovsd %xmm0, %xmm1          # broadcast scalar 'a' to xmm1
    vbroadcastsd %xmm1, %ymm0    # broadcast 'a' to all 4 lanes of ymm0
    
    movq %rdi, %rcx              # copy n to rcx for loop counter
    shrq $3, %rcx                # rcx = n / 8 (number of 4-double vectors per loop iteration * 2)
    jz .Ltail_setup              # if n < 8, skip vectorized loop
    
    vxorps %ymm1, %ymm1, %ymm1   # zero ymm1 (not strictly needed but good practice)
    vxorps %ymm2, %ymm2, %ymm2
    vxorps %ymm3, %ymm3, %ymm3
    vxorps %ymm4, %ymm4, %ymm4

.Lvector_loop:
    # Load 4 doubles from x (32 bytes)
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    
    # Load 4 doubles from y (32 bytes)
    vmovupd (%rdx), %ymm3
    vmovupd 32(%rdx), %ymm4
    
    # Compute y + a*x
    vfmadd231pd %ymm0, %ymm1, %ymm3  # ymm3 = ymm3 + ymm0 * ymm1
    vfmadd231pd %ymm0, %ymm2, %ymm4  # ymm4 = ymm4 + ymm0 * ymm2
    
    # Store results back to y
    vmovupd %ymm3, (%rdx)
    vmovupd %ymm4, 32(%rdx)
    
    addq $64, %rsi               # advance x by 64 bytes (8 doubles)
    addq $64, %rdx               # advance y by 64 bytes (8 doubles)
    decq %rcx
    jnz .Lvector_loop
    
    # Handle remaining elements (n % 8)
    andq $7, %rdi
    jz .Ldone
    
.Ltail_setup:
    movq %rdi, %rcx              # rcx = remaining count (1-7)
    cmpq $4, %rcx
    jl .Lscalar_loop             # if < 4, go to scalar loop
    
    # Process 4 elements with 256-bit load/store
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rdx)
    
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx
    jz .Ldone
    
.Lscalar_loop:
    # Process remaining 1-3 elements with scalar operations
    vmovsd (%rsi), %xmm1
    vfmadd231sd %xmm0, %xmm1, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lscalar_loop
    
.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
