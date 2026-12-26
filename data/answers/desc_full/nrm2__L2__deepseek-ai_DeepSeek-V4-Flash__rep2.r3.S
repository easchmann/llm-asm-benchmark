    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    xorps   %xmm0, %xmm0       # accumulate sum in xmm0 (scalar)
    
    # Vectorized path for chunks of 4
    mov     %rdi, %rcx
    shr     $2, %rcx           # number of 4-element chunks
    test    %rcx, %rcx
    jz      .Lremainder_start
    
    vxorpd  %ymm1, %ymm1, %ymm1  # zero the vector accumulator
    
.Lloop4:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $32, %rsi          # move pointer by 4 doubles (32 bytes)
    dec     %rcx
    jnz     .Lloop4
    
    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vpermilpd $0b01, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0
    
.Lremainder_start:
    # Handle remainder (n % 4)
    mov     %rdi, %rcx
    and     $3, %rcx
    test    %rcx, %rcx
    jz      .Lsqrt
    
.Lremainder:
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    add     $8, %rsi
    dec     %rcx
    jnz     .Lremainder
    
.Lsqrt:
    sqrtsd  %xmm0, %xmm0
    ret
    .size nrm2, .-nrm2
