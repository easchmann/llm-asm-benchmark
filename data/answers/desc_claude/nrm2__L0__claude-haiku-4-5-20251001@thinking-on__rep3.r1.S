.globl nrm2
.text

nrm2:
    xorpd %xmm0, %xmm0
    
    mov %rdi, %rax
    shr $1, %rax
    
    test %rax, %rax
    jz .handle_odd
    
.loop:
    movapd (%rsi), %xmm1
    mulpd %xmm1, %xmm1
    addpd %xmm1, %xmm0
    
    add $16, %rsi
    dec %rax
    jnz .loop
    
.handle_odd:
    test $1, %rdi
    jz .finish
    
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
.finish:
    movapd %xmm0, %xmm1
    shufpd $1, %xmm1, %xmm1
    addsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    
    ret
