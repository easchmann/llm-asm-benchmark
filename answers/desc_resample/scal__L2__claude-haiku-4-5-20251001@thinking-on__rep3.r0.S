.globl scal
scal:
    xor %rax, %rax
    mov %rdi, %rcx
    cmp $4, %rdi
    jl .L_process_scalar
    
    vbroadcastsd %xmm0, %ymm1
    shr $2, %rcx
    
.L_vector_loop:
    test %rcx, %rcx
    jz .L_process_remainder
    
    vmovupd (%rsi, %rax, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi, %rax, 8)
    
    add $4, %rax
    dec %rcx
    jnz .L_vector_loop
    
.L_process_remainder:
    mov %rdi, %rcx
    and $3, %rcx
    
.L_process_scalar:
    test %rcx, %rcx
    jz .L_end
    
.L_scalar_loop:
    movsd (%rsi, %rax, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi, %rax, 8)
    
    inc %rax
    dec %rcx
    jnz .L_scalar_loop
    
.L_end:
    ret
