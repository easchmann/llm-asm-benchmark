.global trmv
trmv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r8        /* Save n */
    mov %rsi, %r9        /* Save L */
    mov %rdx, %r10       /* Save x */
    mov %rcx, %r11       /* Save y */
    
    /* Main loop over rows */
    xor %r12, %r12       /* i = 0 */
    
.outer_loop:
    cmp %r8, %r12        /* if i >= n, exit */
    jge .done
    
    /* Calculate L offset for row i: i * n */
    mov %r12, %rax
    imul %r8, %rax       /* rax = i * n */
    
    /* Set up pointers for this row */
    mov %r9, %rsi        /* L */
    add %rax, %rsi       /* L + i*n */
    
    /* j loop: from 0 to i */
    xor %r13, %r13       /* j = 0 */
    vzeroupper
    vmovsd .zero(%rip), %xmm0
    
.inner_loop:
    mov %r12, %rbx
    inc %rbx             /* rbx = i + 1 */
    cmp %rbx, %r13       /* if j >= i+1, done with inner loop */
    jge .update_y
    
    /* Check if we can use vector operations */
    mov %r12, %rax
    sub %r13, %rax       /* rax = i - j */
    cmp $3, %rax         /* if i-j < 3, use scalar */
    jl .scalar_loop
    
    /* Vector path - process 4 elements at a time using AVX */
    mov %r10, %rdx       /* x */
    mov %r13, %r15
    imul $8, %r15
    add %r15, %rdx       /* x + j */
    
    mov %rsi, %rcx       /* L row */
    mov %r13, %r15
    imul $8, %r15
    add %r15, %rcx       /* L + j */
    
    /* Load 4 doubles from x[j..j+3] */
    vmovupd (%rdx), %ymm1
    
    /* For L, we need to load from 4 different rows */
    /* This is complex due to row-major layout with varying stride */
    /* Let's use scalar approach for simplicity and correctness */
    
    /* Fallback to scalar */
    jmp .scalar_loop
    
.scalar_loop:
    mov %rsi, %rcx       /* L row */
    mov %r13, %r15
    imul $8, %r15
    add %r15, %rcx       /* L + j */
    
    mov %r10, %rdx       /* x */
    mov %r13, %r15
    imul $8, %r15
    add %r15, %rdx       /* x + j */
    
    vmovsd (%rcx), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %r13
    jmp .inner_loop
    
.update_y:
    /* Store result in y[i] */
    mov %r11, %rcx       /* y */
    mov %r12, %r15
    imul $8, %r15
    add %r15, %rcx       /* y + i*8 */
    
    vmovsd %xmm0, (%rcx)
    
    inc %r12
    jmp .outer_loop
    
.done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.zero:
    .quad 0x0000000000000000
