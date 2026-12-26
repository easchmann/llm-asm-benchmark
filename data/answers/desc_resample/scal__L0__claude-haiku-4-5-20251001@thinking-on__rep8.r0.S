.globl scal
.type scal, @function
scal:
    test %rdi, %rdi
    jle .done
    
    xor %rcx, %rcx
    mov %rdi, %rax
    shr $2, %rax
    
    vbroadcastsd %xmm0, %ymm1
    
    test %rax, %rax
    jz .scalar_only
    
.avx2_loop:
    vmovupd (%rdx, %rcx, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx, %rcx, 8)
    
    add $4, %rcx
    sub $1, %rax
    jnz .avx2_loop
    
.scalar_only:
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    jz .done
    
.scalar_loop:
    movsd (%rdx, %rcx, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdx, %rcx, 8)
    
    add $1, %rcx
    sub $1, %rax
    jnz .scalar_loop
    
.done:
    vzeroupper
    ret
