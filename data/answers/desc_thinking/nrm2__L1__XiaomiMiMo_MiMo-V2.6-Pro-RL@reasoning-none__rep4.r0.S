    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Arguments:
    # rdi: long n (number of elements)
    # rsi: const double *x (pointer to input array)

    # Initialize sum vector (sum_low, sum_high) to 0.0
    vpxor   %ymm0, %ymm0, %ymm0

    cmp     $4, %rdi
    jl      .Lremainder_loop

    # Calculate limit pointer for main loop
    # limit = x + (n & ~3)
    mov     %rdi, %rcx
    and     $-4, %rcx
    lea     (%rsi, %rcx, 8), %rcx

.Lmain_loop:
    # Load 4 doubles using 256-bit load
    vmovupd (%rsi), %ymm2
    
    # Square elements: ymm2 * ymm2
    vmulpd  %ymm2, %ymm2, %ymm3
    
    # Add to accumulator
    vaddpd  %ymm3, %ymm0, %ymm0

    # Advance pointer
    add     $32, %rsi
    
    # Check if we reached limit
    cmp     %rcx, %rsi
    jb      .Lmain_loop

.Lremainder_loop:
    # Check if loop is done (n == 0)
    test    %rdi, %rdi
    jz      .Laccumulate

    # Load 1 double
    vmovsd  (%rsi), %xmm2
    
    # Square and add
    vfmadd231sd %xmm2, %xmm2, %xmm0

    # Advance pointer and decrement count
    add     $8, %rsi
    dec     %rdi
    jmp     .Lremainder_loop

.Laccumulate:
    # Horizontal sum of the 4 doubles in ymm0
    
    # Extract upper 128 bits (sum_high) and add to lower 128 bits (sum_low)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    # Now sum the 2 doubles in xmm0 [s0, s1]
    # Permute to [s1, s0] and add
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # Compute square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    # Zero upper bits for value stability (optional, ensures no NaN leak from upper lanes)
    vzeroupper
    
    ret
