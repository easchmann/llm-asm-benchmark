.text
.globl scal
scal:
    test %rdi, %rdi
    jle .Lend
    
    vbroadcastsd %xmm0, %ymm0
    
    xor %rax, %rax
    mov %rdi, %rcx
    shr $2, %rcx
    
.Lvec_loop:
    test %rcx, %rcx
    jz .Lremaining
    
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    
    add $4, %rax
    dec %rcx
    jmp .Lvec_loop
    
.Lremaining:
.Lscalar_loop:
    cmp %rax, %rdi
    jle .Lend
    
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    
    inc %rax
    jmp .Lscalar_loop
    
.Lend:
    vzeroupper
    ret
