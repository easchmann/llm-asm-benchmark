    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    /* System V: rdi = n, rsi = x */
    vxorpd %ymm0, %ymm0, %ymm0   /* acc = 0.0 */
    
    /* Process in chunks of 4 */
    mov %rdi, %rax
    xor %ecx, %ecx
    mov %rax, %rdx
    shr $2, %rdx                  /* n/4 */
    
    test %rdx, %rdx
    jz .Lremainder
    
.Lloop4:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rcx
    dec %rdx
    jnz .Lloop4
    
    /* Horizontal sum of 4 lanes */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* XMM0 now has sum in low 64 bits */
    
    /* Fall through to remainder */
.Lremainder:
    and $3, %eax                  /* n % 4 */
    test %eax, %eax
    jz .Lsqrt
    
    /* Process remainder scalars */
    mov %eax, %edx
.Lloop1:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    dec %edx
    jnz .Lloop1
    
.Lsqrt:
    sqrtsd %xmm0, %xmm0
    ret
    
    .size nrm2, .-nrm2
