.globl nrm2
.type nrm2, @function
nrm2:
    test    %rdi, %rdi
    jle     .Lzero
    
    vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator
    vxorpd  %xmm1, %xmm1, %xmm1    # scalar accumulator
    
    xor     %rax, %rax             # index = 0
    mov     %rdi, %rcx
    shr     $2, %rcx               # number of 4-element chunks
    
    test    %rcx, %rcx
    jz      .Lscalar_only
    
.Lvector_loop:
    vmovupd (%rsi, %rax, 8), %ymm2  # load 4 doubles
    vmulpd  %ymm2, %ymm2, %ymm2     # square them
    vaddpd  %ymm2, %ymm0, %ymm0     # accumulate
    
    add     $4, %rax
    dec     %rcx
    jne     .Lvector_loop
    
.Lscalar_only:
    mov     %rdi, %rcx
    and     $3, %rcx               # remainder = n % 4
    test    %rcx, %rcx
    jz      .Lsum_result
    
.Lscalar_loop:
    movsd   (%rsi, %rax, 8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    
    inc     %rax
    dec     %rcx
    jne     .Lscalar_loop
    
.Lsum_result:
    # Sum the 4 packed doubles in ymm0
    # Extract high 128 bits
    vextractf128 $1, %ymm0, %xmm2
    
    # Add to low 128 bits
    vaddpd  %xmm2, %xmm0, %xmm0
    
    # Now xmm0 contains [a+c, b+d]
    # Use horizontal add to sum them
    vhaddpd %xmm0, %xmm0, %xmm0
    
    # Add the scalar accumulator
    addsd   %xmm1, %xmm0
    
    # Compute sqrt and return
    sqrtsd  %xmm0, %xmm0
    ret
    
.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    sqrtsd  %xmm0, %xmm0
    ret

.size nrm2, . - nrm2
