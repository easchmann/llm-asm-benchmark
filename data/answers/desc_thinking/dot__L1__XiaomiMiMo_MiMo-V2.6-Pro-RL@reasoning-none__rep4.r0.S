    .globl dot
    .text
    .type dot, @function
dot:
    # Arguments: n = %rdi, x = %rsi, y = %rdx

    xorps   %xmm0, %xmm0        # Accumulator for scalar tail / fallback

    # Check alignment of x and y for 32-byte AVX loads
    mov     %rsi, %rax
    or      %rdx, %rax
    test    $0x1f, %rax
    jnz     .Lscalar_fallback

    # Process 4 doubles at a time (256-bit)
    mov     %rdi, %rcx
    shr     $2, %rcx            # rcx = n / 4
    jz      .Ltail_loop         # If < 4 elements, skip to tail

    vxorpd  %ymm0, %ymm0, %ymm0  # Zero 256-bit accumulator
.Lavx_loop:
    vmovapd (%rsi), %ymm1
    vmovapd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lavx_loop

    # Horizontally sum the accumulator
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Handle remaining elements (0-3) 
    and     $3, %rdi
    jz      .Lreturn

.Ltail_loop:
    # This label is also the entry point if n < 4 or alignment fails
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Ltail_loop

    vzeroupper
    ret

.Lscalar_fallback:
    # Process all n elements using SSE2
    mov     %rdi, %rcx
    xorpd   %xmm1, %xmm1        # Scalar accumulator
.Lscalar_loop:
    movsd   (%rsi), %xmm2
    mulsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm1
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop
    
    movapd  %xmm1, %xmm0
    vzeroupper
    ret

.Lreturn:
    vzeroupper
    ret

    .size dot, .-dot
