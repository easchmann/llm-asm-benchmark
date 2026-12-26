.globl nrm2
nrm2:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r8, %r8
    
    mov %rdi, %rcx
    shr $2, %rcx
    
    jrcxz .remainder
    
.vector_loop:
    vmovupd (%rsi, %r8, 8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $4, %r8
    loop .vector_loop
    
.remainder:
    cmp %r8, %rdi
    jbe .finalize
    
.scalar_loop:
    movsd (%rsi, %r8, 8), %xmm1
    mulsd %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %r8
    cmp %r8, %rdi
    jne .scalar_loop
    
.finalize:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    vzeroupper
    ret
