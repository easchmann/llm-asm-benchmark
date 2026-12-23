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
    
    /* Compute n-2 and n-1 for loops */
    subq    $2, %r13          /* n-2 for loop bounds */
    leaq    1(%r13), %rbx     /* n-1 */
    
    /* Check if n-2 <= 0 (i.e., n <= 2) */
    testq   %r13, %r13
    jle     .Lend

    /* Main time loop */
.Ltloop:
    /* Compute B from A */
    movq    $1, %rcx          /* i = 1 */
.LrowB:
    movq    %r13, %rax        /* j limit = n-2 */
    xorq    %r8, %r8          /* j = 1 */
    
    /* Calculate base index for row i: (i * n) */
    movq    %rcx, %rdx
    imulq   %r13, %rdx
    addq    %rdx, %rdx
    addq    %rcx, %rdx        /* i*n + i adjustment for n+1 */
    
    /* Actually i*n is better computed as: i * (n) = i * (n-2+2) */
    /* Let's compute more carefully: */
    
    /* Compute i*n directly */
    movq    %r13, %rax
    addq    $2, %rax          /* original n */
    movq    %rcx, %rdx
    imulq   %rax, %rdx        /* i * n */
    
.LcolB:
    /* B[i*n + j] = 0.2 * (A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[(i+1)*n+j] + A[(i-1)*n+j]) */
    
    /* Load A[i*n+j] */
    movq    %rdx, %rax        
    addq    %r8, %rax         /* i*n + j */
    vmovsd  (%r14,%rax,8), %xmm0
    
    /* Load A[i*n+j-1] */
    leaq    -1(%rax), %r9
    vmovsd  (%r14,%r9,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Load A[i*n+j+1] */
    leaq    1(%rax), %r9
    vmovsd  (%r14,%r9,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Load A[(i+1)*n+j] */
    movq    %rdx, %rax
    addq    %r13, %rax
    addq    $2, %rax          /* (i+1)*n */
    addq    %r8, %rax
    vmovsd  (%r14,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Load A[(i-1)*n+j] */
    movq    %rdx, %rax
    subq    %r13, %rax
    subq    $2, %rax          /* (i-1)*n */
    addq    %r8, %rax
    vmovsd  (%r14,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Multiply by 0.2 */
    vmovsd  .Lpoint_2(%rip), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    
    /* Store to B[i*n+j] */
    movq    %rdx, %rax
    addq    %r8, %rax
    vmovsd  %xmm0, (%r15,%rax,8)
    
    /* Increment j */
    incq    %r8
    cmpq    %r13, %r8
    jl      .LcolB
    
    /* Next i */
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .LrowB
    /* Note: i goes from 1 to n-2 inclusive */
    
    /* Compute A from B (similar) */
    movq    $1, %rcx          /* i = 1 */
.LrowA:
    movq    %r13, %rax        /* j limit = n-2 */
    xorq    %r8, %r8          /* j = 1 */
    
    /* Compute i*n */
    movq    %r13, %rax
    addq    $2, %rax          /* original n */
    movq    %rcx, %rdx
    imulq   %rax, %rdx        /* i * n */
    
.LcolA:
    /* A[i*n+j] = 0.2 * (B[i*n+j] + B[i*n+j-1] + B[i*n+j+1] + B[(i+1)*n+j] + B[(i-1)*n+j]) */
    
    /* Load B[i*n+j] */
    movq    %rdx, %rax        
    addq    %r8, %rax         /* i*n + j */
    vmovsd  (%r15,%rax,8), %xmm0
    
    /* Load B[i*n+j-1] */
    leaq    -1(%rax), %r9
    vmovsd  (%r15,%r9,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Load B[i*n+j+1] */
    leaq    1(%rax), %r9
    vmovsd  (%r15,%r9,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Load B[(i+1)*n+j] */
    movq    %rdx, %rax
    addq    %r13, %rax
    addq    $2, %rax          /* (i+1)*n */
    addq    %r8, %rax
    vmovsd  (%r15,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Load B[(i-1)*n+j] */
    movq    %rdx, %rax
    subq    %r13, %rax
    subq    $2, %rax          /* (i-1)*n */
    addq    %r8, %rax
    vmovsd  (%r15,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Multiply by 0.2 */
    vmovsd  .Lpoint_2(%rip), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    
    /* Store to A[i*n+j] */
    movq    %rdx, %rax
    addq    %r8, %rax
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

    .section .rodata
.Lpoint_2:
    .double 0.2
    .size jacobi2d, .-jacobi2d
