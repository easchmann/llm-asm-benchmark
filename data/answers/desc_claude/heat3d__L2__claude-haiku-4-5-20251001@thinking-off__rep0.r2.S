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
    sub $8, %rsp
    
    mov %rdi, %r12      /* r12 = tsteps */
    mov %rsi, %r13      /* r13 = n */
    mov %rdx, %r14      /* r14 = A */
    mov %rcx, %r15      /* r15 = B */
    
    /* Precompute n*n */
    mov %r13, %rax
    imul %r13, %rax
    mov %rax, %rbx      /* rbx = n*n */
    
    /* Load coefficient 0.125 */
    movsd .Lcoeff(%rip), %xmm8
    
    xor %r11, %r11      /* r11 = time step counter */
    
.Ltstep_loop:
    cmp %r12, %r11
    jge .Ldone
    
    /* Determine src and dst based on step parity */
    test $1, %r11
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
    mov $1, %r8         /* i = 1 */
    
.Lloop_i:
    mov %r13, %rax
    sub $1, %rax        /* n-1 */
    cmp %rax, %r8
    jge .Lnext_tstep
    
    /* Compute i*n*n */
    mov %r8, %rax
    imul %rbx, %rax     /* off_i = i*n*n */
    mov %rax, -8(%rbp)  /* save off_i on stack */
    
    mov $1, %rcx        /* j = 1 */
    
.Lloop_j:
    mov %r13, %rax
    sub $1, %rax        /* n-1 */
    cmp %rax, %rcx
    jge .Linc_i
    
    /* Compute j*n */
    mov %rcx, %rdx
    imul %r13, %rdx     /* j*n */
    mov -8(%rbp), %rax
    add %rax, %rdx      /* off = i*n*n + j*n */
    mov %rdx, -8(%rbp)  /* save off_j on stack */
    
    mov $1, %rsi        /* k = 1 */
    
.Lloop_k:
    mov %r13, %rax
    sub $1, %rax        /* n-1 */
    cmp %rax, %rsi
    jge .Linc_j
    
    mov -8(%rbp), %r12
    add %rsi, %r12      /* idx = i*n*n + j*n + k */
    
    /* Load center */
    movsd (%r9, %r12, 8), %xmm0
    
    /* D_i computation: A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k] */
    movsd (%r9, %r12, 8), %xmm1
    addsd %xmm1, %xmm1  /* 2*A[i,j,k] */
    
    mov %r12, %rax
    add %rbx, %rax      /* i+1 */
    movsd (%r9, %rax, 8), %xmm2
    addsd %xmm2, %xmm1  /* 2*A[i,j,k] + A[i+1,j,k] */
    
    mov %r12, %rax
    sub %rbx, %rax      /* i-1 */
    movsd (%r9, %rax, 8), %xmm2
    addsd %xmm2, %xmm1  /* 2*A[i,j,k] + A[i+1,j,k] + A[i-1,j,k] */
    
    movsd (%r9, %r12, 8), %xmm2
    addsd %xmm2, %xmm2  /* 2*A[i,j,k] */
    subsd %xmm2, %xmm1  /* D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k] */
    movsd %xmm1, %xmm3
    
    /* D_j computation: A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k] */
    movsd (%r9, %r12, 8), %xmm1
    addsd %xmm1, %xmm1  /* 2*A[i,j,k] */
    
    mov %r12, %rax
    add %r13, %rax      /* j+1 */
    movsd (%r9, %rax, 8), %xmm2
    addsd %xmm2, %xmm1  /* 2*A[i,j,k] + A[i,j+1,k] */
    
    mov %r12, %rax
    sub %r13, %rax      /* j-1 */
    movsd (%r9, %rax, 8), %xmm2
    addsd %xmm2, %xmm1  /* 2*A[i,j,k] + A[i,j+1,k] + A[i,j-1,k] */
    
    movsd (%r9, %r12, 8), %xmm2
    addsd %xmm2, %xmm2  /* 2*A[i,j,k] */
    subsd %xmm2, %xmm1  /* D_j */
    movsd %xmm1, %xmm4
    
    /* D_k computation: A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1] */
    movsd (%r9, %r12, 8), %xmm1
    addsd %xmm1, %xmm1  /* 2*A[i,j,k] */
    
    mov %r12, %rax
    add $1, %rax        /* k+1 */
    movsd (%r9, %rax, 8), %xmm2
    addsd %xmm2, %xmm1  /* 2*A[i,j,k] + A[i,j,k+1] */
    
    mov %r12, %rax
    sub $1, %rax        /* k-1 */
    movsd (%r9, %rax, 8), %xmm2
    addsd %xmm2, %xmm1  /* 2*A[i,j,k] + A[i,j,k+1] + A[i,j,k-1] */
    
    movsd (%r9, %r12, 8), %xmm2
    addsd %xmm2, %xmm2  /* 2*A[i,j,k] */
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
    movsd %xmm3, (%r10, %r12, 8)
    
    inc %rsi
    jmp .Lloop_k
    
.Linc_j:
    inc %rcx
    jmp .Lloop_j
    
.Linc_i:
    inc %r8
    jmp .Lloop_i
    
.Lnext_tstep:
    inc %r11
    jmp .Ltstep_loop
    
.Ldone:
    add $8, %rsp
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
