.globl nrm2
nrm2:
    vxorpd %xmm0, %xmm0, %xmm0
    xor %r8, %r8
    
    mov %rdi, %rcx
    shr $2, %rcx
    
    jrcxz .remainder
    
    vxorpd %ymm1, %ymm1, %ymm1
    
.vector_loop:
    vmovupd (%rsi, %r8, 8), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    
    add $4, %r8
    loop .vector_loop
    
.remainder:
    cmp %r8, %rdi
    jbe .finalize
    
.scalar_loop:
    movsd (%rsi, %r8, 8), %xmm2
    mulsd %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    
    inc %r8
    cmp %r8, %rdi
    jne .scalar_loop
    
.finalize:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm0
    
    vzeroupper
    ret
