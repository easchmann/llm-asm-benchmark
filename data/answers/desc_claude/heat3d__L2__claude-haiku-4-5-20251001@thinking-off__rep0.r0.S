.globl heat3d
.text

/*
 * heat3d(long tsteps, long n, double *A, double *B)
 * rdi = tsteps
 * rsi = n
 * rdx = A
 * rcx = B
 */
heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12      /* tsteps */
    mov %rsi, %r13      /* n */
    mov %rdx, %r14      /* A */
    mov %rcx, %r15      /* B */
    
    /* Precompute n*n */
    mov %r13, %rax
    imul %r13, %rax
    mov %rax, %rbx      /* rbx = n*n */
    
    /* Load coefficient 0.125 */
    movsd .Lcoeff(%rip), %xmm8
    
    xor %r8, %r8        /* r8 = time step counter */
    
.Ltstep_loop:
    cmp %r12, %r8
    jge .Ldone
    
    /* Determine src and dst based on step parity */
    test $1, %r8
    jz .Leven_step
    
    /* Odd step: B = A + stencil */
    mov %r14, %r9       /* src = A */
    mov %r15, %r10      /* dst = B */
    jmp .Lstencil
    
.Leven_step:
    /* Even step: A = B + stencil */
    mov %r15, %r9       /* src = B */
    mov %r14, %r10      /* dst = A */
    
.Lstencil:
    /* src in r9, dst in r10 */
    xor %r11, %r11      /* i = 0 */
    
.Lloop_i:
    cmp %r13, %r11
    jge .Lnext_tstep
    
    /* Compute i*n*n */
    mov %r11, %rax
    imul %rbx, %rax     /* off_i = i*n*n */
    
    mov $1, %r12b       /* j = 1 */
    
.Lloop_j:
    mov %r13, %rcx
    sub $2, %rcx
    cmp %rcx, %r12b
    jge .Linc_i
    
    /* Compute j*n and add to i offset */
    movzbl %r12b, %rcx
    mov %rcx, %rdx
    imul %r13, %rdx     /* j*n */
    add %rax, %rdx      /* off = i*n*n + j*n */
    
    mov $1, %r12c       /* k = 1 */
    
.Lloop_k:
    mov %r13, %rcx
    sub $2, %rcx
    cmp %rcx, %r12c
    jge .Linc_j
    
    movzbl %r12c, %rcx
    mov %rdx, %rsi
    add %rcx, %rsi      /* idx = i*n*n + j*n + k */
    
    /* Load center */
    movsd (%r9, %rsi, 8), %xmm0
    
    /* D_i computation */
    movsd (%r9, %rsi, 8), %xmm1
    addsd %xmm1, %xmm1
    
    mov %rsi, %rax
    add %rbx, %rax      /* i+1 */
    movsd (%r9, %rax, 8), %xmm1
    
    mov %rsi, %rax
    sub %rbx, %rax      /* i-1 */
    movsd (%r9, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    movsd (%r9, %rsi, 8), %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1  /* D_i */
    movsd %xmm1, %xmm3
    
    /* D_j computation */
    movsd (%r9, %rsi, 8), %xmm1
    addsd %xmm1, %xmm1
    
    mov %rsi, %rax
    add %r13, %rax      /* j+1 */
    movsd (%r9, %rax, 8), %xmm1
    
    mov %rsi, %rax
    sub %r13, %rax      /* j-1 */
    movsd (%r9, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    movsd (%r9, %rsi, 8), %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1  /* D_j */
    movsd %xmm1, %xmm4
    
    /* D_k computation */
    movsd (%r9, %rsi, 8), %xmm1
    addsd %xmm1, %xmm1
    
    mov %rsi, %rax
    add $1, %rax        /* k+1 */
    movsd (%r9, %rax, 8), %xmm1
    
    mov %rsi, %rax
    sub $1, %rax        /* k-1 */
    movsd (%r9, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    movsd (%r9, %rsi, 8), %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1  /* D_k */
    movsd %xmm1, %xmm5
    
    /* Sum laplacian */
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    
    /* Multiply by 0.125 */
    mulsd %xmm8, %xmm3
    
    /* Add to center value */
    addsd %xmm0, %xmm3
    
    /* Store result */
    movsd %xmm3, (%r10, %rsi, 8)
    
    inc %r12c
    jmp .Lloop_k
    
.Linc_j:
    inc %r12b
    jmp .Lloop_j
    
.Linc_i:
    inc %r11
    jmp .Lloop_i
    
.Lnext_tstep:
    inc %r8
    jmp .Ltstep_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.data
.Lcoeff:
    .double 0.125
