.globl nrm2
.text
nrm2:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rcx, %rcx
    mov %rdi, %rax
    
    cmp $4, %rax
    jl .Lloop_scalar
    
.Lloop_avx2:
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $4, %rcx
    sub $4, %rax
    cmp $4, %rax
    jge .Lloop_avx2
    
.Lloop_scalar:
    cmp $0, %rax
    jle .Lsum_horizontal
    
    movsd (%rsi, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %rcx
    sub $1, %rax
    jmp .Lloop_scalar
    
.Lsum_horizontal:
    vextractf128 $1, %ymm0, %xmm1
    addpd %xmm1, %xmm0
    movhlps %xmm0, %xmm1
    addsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    ret
