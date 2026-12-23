    .text
    .globl axpy
    .type axpy, @function
axpy:
    /* rdi = n, rsi = x, rdx = y, xmm0 = a */
    
    /* Broadcast a to all four lanes of ymm0 */
    /* Using AVX2's vpbroadcastq (works on xmm source) */
    vpbroadcastq %xmm0, %ymm0
    
    /* rax = n & -4  (round n down to multiple of 4) */
    movq %rdi, %rax
    andq $-4, %rax
    
    /* rcx = i = 0 */
    xorl %ecx, %ecx
    
    /* Vector loop */
    cmpq %rax, %rcx
    jge .Lscalar_loop
    
.Lvector_loop:
    /* load x[i..i+3] */
    vmovupd (%rsi,%rcx,8), %ymm1
    /* ymm1 = a * x[i..i+3] */
    vmulpd %ymm0, %ymm1, %ymm1
    /* load y[i..i+3], add to product */
    vaddpd (%rdx,%rcx,8), %ymm1, %ymm1
    /* store result back to y[i..i+3] */
    vmovupd %ymm1, (%rdx,%rcx,8)
    
    /* i += 4 */
    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop
    
.Lscalar_loop:
    /* scalar loop for remaining elements */
    cmpq %rdi, %rcx
    jge .Ldone
    
.Lscalar_iter:
    /* load x[i] as scalar into xmm1 */
    vmovsd (%rsi,%rcx,8), %xmm1
    /* xmm1 = a * x[i] */
    vmulsd %xmm0, %xmm1, %xmm1
    /* load y[i], add product */
    vaddsd (%rdx,%rcx,8), %xmm1, %xmm1
    /* store back to y[i] */
    vmovsd %xmm1, (%rdx,%rcx,8)
    
    /* i += 1 */
    incq %rcx
    cmpq %rdi, %rcx
    jl .Lscalar_iter
    
.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
