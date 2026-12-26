.globl dot
dot:
    vxorpd %ymm0, %ymm0, %ymm0
    
    mov %rdi, %rax
    and $3, %rax
    shr $2, %rdi
    
    test %rdi, %rdi
    jz .handle_remainder
    
.vector_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $32, %rsi
    add $32, %rdx
    
    dec %rdi
    jnz .vector_loop
    
.handle_remainder:
    test %rax, %rax
    jz .sum_result
    
.scalar_loop:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rax
    jnz .scalar_loop
    
.sum_result:
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0
    
    movapd %xmm0, %xmm1
    shufpd $1, %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    vzeroupper
    ret
