    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # Arguments:
    # rdi: long n (number of elements)
    # rsi: const double *x (pointer to input array)

    # total count
    mov     %rdi, %rcx

    # If n < 4, skip vector loop
    cmp     $4, %rdi
    jl      .Lscalar_pre

    # limit = x + (n & ~3) * 8
    mov     %rdi, %rdx
    and     $-4, %rdx
    lea     (%rsi, %rdx, 8), %rdx   # rdx = end of vector portion

    # Initialize sum vector to 0.0
    vpxor   %ymm0, %ymm0, %ymm0

.Lvector_loop:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $32, %rsi
    cmp     %rdx, %rsi
    jb      .Lvector_loop

    # Horizontal sum of the 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    jmp     .Lremainder

.Lscalar_pre:
    # No vectorized portion; start scalar sum at 0.0
    vxorpd  %xmm0, %xmm0, %xmm0

.Lremainder:
    # x at this point + (n & ~3) * 8:
    # We need to handle remaining elements starting at current rsi
    # Compute n_left = n - (rsi - x)/8
    # Actually easier: we saved rcx = n. 
    # Compute elements already processed = (rsi - x_orig) / 8
    # Actually recompute using a different approach:
    
    # Save original x pointer in r8 (x_orig)
    # But we already clobbered rsi. Let's recompute from scratch.
    # Instead: total elements = n (rcx). Vectorized handled = (n & ~3) when rcx >= 4, else 0.
    
    cmp     $4, %rcx
    jl      .Lhandle_all_scalar

    # Vector handled (n & ~3) elements
    # Remainder count = n & 3
    mov     %rcx, %r9
    and     $3, %r9
    test    %r9, %r9
    jz      .Lfinish
    
    # r9 == remainder count, continue scalar

.Lscalar_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    add     $8, %rsi
    dec     %r9
    jnz     .Lscalar_loop

    jmp     .Lfinish

.Lhandle_all_scalar:
    # n < 4, all elements scalar, n = rcx
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rcx, %r9

.Lscalar_loop2:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    add     $8, %rsi
    dec     %r9
    jnz     .Lscalar_loop2

.Lfinish:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
