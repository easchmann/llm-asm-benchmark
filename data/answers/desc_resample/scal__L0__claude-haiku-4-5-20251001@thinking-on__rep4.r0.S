.globl scal
scal:
    test %rdi, %rdi
    jle .L_done
    
    vbroadcastsd %xmm0, %ymm1
    
    xor %rax, %rax
    
.L_avx2_loop:
    mov %rdi, %rcx
    sub %rax, %rcx
    
    cmp $4, %rcx
    jl .L_scalar_loop
    
    vmovupd (%rsi, %rax, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi, %rax, 8)
    
    add $4, %rax
    jmp .L_avx2_loop
    
.L_scalar_loop:
    cmp %rax, %rdi
    jle .L_done
    
    vmovsd (%rsi, %rax, 8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi, %rax, 8)
    
    inc %rax
    jmp .L_scalar_loop
    
.L_done:
    ret
