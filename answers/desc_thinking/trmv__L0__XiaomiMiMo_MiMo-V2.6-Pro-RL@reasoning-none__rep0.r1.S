.global trmv
.text
trmv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    vzeroupper

    mov %rdi, %r8        /* Save n */
    mov %rsi, %r9        /* Save L */
    mov %rdx, %r10       /* Save x */
    mov %rcx, %r11       /* Save y */
    
    /* Main loop over rows */
    xor %r12, %r12       /* i = 0 */
    
.outer_loop:
    cmp %r8, %r12        /* if i >= n, exit */
    jge .done
    
    /* Calculate L offset for row i in bytes: i * n * 8 */
    mov %r12, %rax
    imul %r8, %rax       /* rax = i * n (in doubles) */
    lea (%r9,%rax,8), %rsi  /* rsi = &L[i*n] */
    
    /* Count of elements = i + 1 */
    lea 1(%r12), %rbx    /* rbx = i + 1 */
    
    /* Initialize accumulator */
    vxorpd %xmm0, %xmm0, %xmm0
    
    xor %r13, %r13       /* j = 0 */
    
    /* --- Vector loop (4 at a time) --- */
.q_loop:
    mov %rbx, %rax
    sub %r13, %rax       /* rax = i + 1 - j */
    cmp $4, %rax
    jl .q_done
    
    /* Load 4 doubles from L */
    vmovupd (%rsi,%r13,8), %ymm1
    /* Load 4 doubles from x */
    vmulpd (%r10,%r13,8), %ymm1, %ymm1
    /* Add into accumulators */
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $4, %r13
    jmp .q_loop
    
.q_done:
    /* Horizontal sum of ymm0 -> xmm2 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    
    /* --- Scalar tail loop --- */
.s_loop:
    cmp %r13, %rbx
    jle .s_done
    
    vmovsd (%rsi,%r13,8), %xmm1
    vmulsd (%r10,%r13,8), %xmm1, %xmm1
    
    /* Add to accumulator (xmm2) */
    vaddsd %xmm1, %xmm2, %xmm2
    
    inc %r13
    jmp .s_loop
    
.s_done:
    /* Store result in y[i] */
    vmovsd %xmm2, (%r11,%r12,8)
    
    inc %r12
    jmp .outer_loop
    
.done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
