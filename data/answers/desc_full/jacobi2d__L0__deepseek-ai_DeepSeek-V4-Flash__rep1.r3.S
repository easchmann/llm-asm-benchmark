.text
.globl jacobi2d
.type jacobi2d, @function

/* 
   jacobi2d(tsteps, n, A, B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B
*/

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Save arguments */
    movq    %rdi, %r12        /* tsteps */
    movq    %rsi, %r13        /* n */
    movq    %rdx, %r14        /* A */
    movq    %rcx, %r15        /* B */
    
    /* Compute n-1 for loop bounds (last index) */
    movq    %r13, %r11        /* r11 = original n */
    subq    $1, %r13          /* r13 = n-1 (loop upper bound, exclusive) */
    
    /* Check if n <= 2 */
    cmpq    $2, %r11
    jle     .Lend

    /* Main time loop */
.Ltloop:
    /* Compute B from A */
    movq    $1, %rcx          /* i = 1 */
.LrowB:
    xorq    %r8, %r8          /* j = 1 */
    
    /* Compute i*n */
    movq    %r11, %rax        /* original n */
    movq    %rcx, %rdx
    imulq   %rax, %rdx        /* i * n */
    
.LcolB:
    /* B[i*n+j] = 0.2 * (A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[(i+1)*n+j] + A[(i-1)*n+j]) */
    
    /* Load A[i*n+j] */
    leaq    (%rdx,%r8), %rax  /* i*n + j */
    vmovsd  (%r14,%rax,8), %xmm0
    
    /* Load A[i*n+j-1] */
    leaq    -1(%rdx,%r8), %r9
    vmovsd  (%r14,%r9,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Load A[i*n+j+1] */
    leaq    1(%rdx,%r8), %r9
    vmovsd  (%r14,%r9,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Load A[(i+1)*n+j] */
    movq    %rdx, %rax
    addq    %r11, %rax        /* (i+1)*n */
    addq    %r8, %rax
    vmovsd  (%r14,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Load A[(i-1)*n+j] */
    movq    %rdx, %rax
    subq    %r11, %rax        /* (i-1)*n */
    addq    %r8, %rax
    vmovsd  (%r14,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Multiply by 0.2 */
    vmovsd  .Lpoint_2(%rip), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    
    /* Store to B[i*n+j] */
    leaq    (%rdx,%r8), %rax
    vmovsd  %xmm0, (%r15,%rax,8)
    
    /* Increment j */
    incq    %r8
    cmpq    %r13, %r8
    jl      .LcolB
    
    /* Next i */
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .LrowB
    
    /* Compute A from B (similar) */
    movq    $1, %rcx          /* i = 1 */
.LrowA:
    xorq    %r8, %r8          /* j = 1 */
    
    /* Compute i*n */
    movq    %r11, %rax        /* original n */
    movq    %rcx, %rdx
    imulq   %rax, %rdx        /* i * n */
    
.LcolA:
    /* A[i*n+j] = 0.2 * (B[i*n+j] + B[i*n+j-1] + B[i*n+j+1] + B[(i+1)*n+j] + B[(i-1)*n+j]) */
    
    /* Load B[i*n+j] */
    leaq    (%rdx,%r8), %rax
    vmovsd  (%r15,%rax,8), %xmm0
    
    /* Load B[i*n+j-1] */
    leaq    -1(%rdx,%r8), %r9
    vmovsd  (%r15,%r9,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Load B[i*n+j+1] */
    leaq    1(%rdx,%r8), %r9
    vmovsd  (%r15,%r9,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Load B[(i+1)*n+j] */
    movq    %rdx, %rax
    addq    %r11, %rax        /* (i+1)*n */
    addq    %r8, %rax
    vmovsd  (%r15,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Load B[(i-1)*n+j] */
    movq    %rdx, %rax
    subq    %r11, %rax        /* (i-1)*n */
    addq    %r8, %rax
    vmovsd  (%r15,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Multiply by 0.2 */
    vmovsd  .Lpoint_2(%rip), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    
    /* Store to A[i*n+j] */
    leaq    (%rdx,%r8), %rax
    vmovsd  %xmm0, (%r14,%rax,8)
    
    /* Increment j */
    incq    %r8
    cmpq    %r13, %r8
    jl      .LcolA
    
    /* Next i */
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .LrowA
    
    /* Decrement tsteps */
    decq    %r12
    jnz     .Ltloop

.Lend:
    /* Restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size jacobi2d, .-jacobi2d

.section .rodata
.Lpoint_2:
    .double 0.2
