.globl scal
.type scal, @function
scal:
    # Arguments (System V x86-64 ABI):
    # rdi = n (number of doubles)
    # xmm0 = a (scalar multiplier)
    # rdx = x (pointer to double array)
    
    # Broadcast scalar a to all 4 positions of ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Calculate number of 4-element chunks to process
    mov rdi, rcx        # rcx = n
    shr rcx, 2          # rcx = n / 4
    
.Lvector_loop:
    test rcx, rcx
    jz .Lremainder
    
    # Load 4 doubles, multiply by a, and store back
    vmovupd (%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    
    # Move to next 4 elements
    add $32, %rdx
    dec rcx
    jnz .Lvector_loop
    
.Lremainder:
    # Process remaining elements (0-3 elements remain)
    and rdi, 3
    
.Lscalar_loop:
    test rdi, rdi
    jz .Lend
    
    # Load 1 double, multiply by a, and store back
    movsd (%rdx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)
    
    # Move to next element
    add $8, %rdx
    dec rdi
    jnz .Lscalar_loop
    
.Lend:
    # Clear upper 128 bits of all YMM registers
    vzeroupper
    ret
