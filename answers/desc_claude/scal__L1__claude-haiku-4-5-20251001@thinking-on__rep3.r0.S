.globl scal
scal:
    test %rdi, %rdi
    jle .done
    
    xor %rcx, %rcx
    
    cmp $4, %rdi
    jl .scalar_loop
    
    vbroadcastsd %xmm0, %ymm0
    
.vector_loop:
    lea 4(%rcx), %rax
    cmp %rax, %rdi
    jl .vector_cleanup
    
    vmovupd (%rdx, %rcx, 8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx, %rcx, 8)
    
    add $4, %rcx
    jmp .vector_loop
    
.vector_cleanup:
    vzeroupper
    
.scalar_loop:
    cmp %rcx, %rdi
    jle .done
    
    movsd (%rdx, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx, %rcx, 8)
    
    inc %rcx
    jmp .scalar_loop
    
.done:
    ret
