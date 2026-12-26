.globl dot
dot:
    vxorpd %ymm0, %ymm0, %ymm0
    
    mov %rdi, %rax
    shr $2, %rax
    test %rax, %rax
    jz .skip_main_loop
    
.main_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $32, %rsi
    add $32, %rdx
    
    dec %rax
    jnz .main_loop
    
.skip_main_loop:
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    jz .do_sum
    
.tail_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $8, %rsi
    add $8, %rdx
    
    dec %rax
    jnz .tail_loop
    
.do_sum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
    vzeroupper
    ret
