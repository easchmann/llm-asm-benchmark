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
    
    mov $1, %rcx        /* j = 1 */
    
.Lloop_j:
    mov %r13, %rax
    sub $1, %rax        /* n-1 */
    cmp %rax, %rcx
    jge .Linc_i
    
    /* Compute i*n*n + j*n */
    mov %r8, %rax
    imul %rbx, %rax     /* i*n*n */
    mov %rcx, %rdx
    imul %r13, %rdx     /* j*n */
    add %rdx, %rax      /* off = i*n*n + j*n */
    mov %rax, %rsi      /* rsi = base offset for this (i,j) */
    
    mov $1, %rdx        /* k = 1 */
    
.Lloop_k:
    mov %r13, %rax
    sub $1, %rax        /* n-1 */
    cmp %rax, %rdx
    jge .Linc_j
    
    mov %rsi, %rax
    add %rdx, %rax      /* idx = i*n*n + j*n + k */
    
    /* Load center value A[i,j,k] */
    movsd (%r9, %rax, 8), %xmm0
    
    /* D_i computation: A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k] */
    movsd (%r9, %rax, 8), %xmm1    /* center */
    mulsd .Lneg2(%rip), %xmm1      /* -2 * center */
    
    mov %rax, %rbp
    add %rbx, %rbp                  /* idx + n*n (i+1) */
    movsd (%r9, %rbp, 8), %xmm2
    addsd %xmm2, %xmm1             /* + A[i+1,j,k] */
    
    mov %rax, %rbp
    sub %rbx, %rbp                  /* idx - n*n (i-1) */
    movsd (%r9, %rbp, 8), %xmm2
    addsd %xmm2, %xmm1             /* + A[i-1,j,k] = D_i */
    
    /* D_j computation: A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k] */
    movsd (%r9, %rax, 8), %xmm2    /* center */
    mulsd .Lneg2(%rip), %xmm2      /* -2 * center */
    
    mov %rax, %rbp
    add %r13, %rbp                  /* idx + n (j+1) */
    movsd (%r9, %rbp, 8), %xmm3
    addsd %xmm3, %xmm2             /* + A[i,j+1,k] */
    
    mov %rax, %rbp
    sub %r13, %rbp                  /* idx - n (j-1) */
    movsd (%r9, %rbp, 8), %xmm3
    addsd %xmm3, %xmm2             /* + A[i,j-1,k] = D_j */
    
    /* D_k computation: A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1] */
    movsd (%r9, %rax, 8), %xmm3    /* center */
    mulsd .Lneg2(%rip), %xmm3      /* -2 * center */
    
    mov %rax, %rbp
    add $1, %rbp                    /* idx + 1 (k+1) */
    movsd (%r9, %rbp, 8), %xmm4
    addsd %xmm4, %xmm3             /* + A[i,j,k+1] */
    
    mov %rax, %rbp
    sub $1, %rbp                    /* idx - 1 (k-1) */
    movsd (%r9, %rbp, 8), %xmm4
    addsd %xmm4, %xmm3             /* + A[i,j,k-1] = D_k */
    
    /* Sum laplacian: D_i + D_j + D_k */
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    /* Multiply by 0.125 */
    mulsd %xmm8, %xmm1
    
    /* Add to center value */
    addsd %xmm0, %xmm1
    
    /* Store result */
    movsd %xmm1, (%r10, %rax, 8)
    
    inc %rdx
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
.Lneg2:
    .double -2.0
