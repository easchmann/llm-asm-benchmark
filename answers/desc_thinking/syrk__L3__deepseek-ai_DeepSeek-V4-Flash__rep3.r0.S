    .text
    .globl syrk
    .type syrk, @function

// void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
// rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            // align stack

    // Preserve alpha and beta in xmm registers
    vmovsd  %xmm0, -8(%rbp)     // store alpha (scratch)
    vmovsd  %xmm1, -16(%rbp)    // store beta (scratch)

    // Loop over rows i = 0 .. n-1
    xorl    %r8d, %r8d          // i = 0
.Lrow_loop:
    cmpq    %rdi, %r8           // i < n ?
    jge     .Ldone

    // Loop over columns j = 0 .. i (lower triangle only)
    xorl    %r9d, %r9d          // j = 0
.Lcol_loop:
    cmpq    %r8, %r9            // j <= i ?
    jg      .Lnext_row

    // Compute index: C[i*n + j]
    movq    %r8, %rax
    imulq   %rdi, %rax          // i*n
    addq    %r9, %rax           // + j
    leaq    (%rdx,%rax,8), %r10 // &C[i*n+j]

    // Compute index: A[i*m + k] for k in 0..m-1
    movq    %r8, %rax
    imulq   %rsi, %rax          // i*m
    addq    %rcx, %rax          // &A[i*m]

    // We'll compute sum = alpha * (A row i dot A row j) + beta * C[i,j]
    // Load C[i,j] into xmm7
    vmovsd  (%r10), %xmm7

    // Initialize accumulator for dot product
    vxorpd  %xmm6, %xmm6, %xmm6 // sum = 0.0

    // If m >= 4, do vectorized loop in chunks of 4
    movq    %rsi, %r11          // m
    xorl    %r12d, %r12d        // k = 0

    // Check if m >= 4
    cmpq    $4, %r11
    jl      .Lscalar_loop

    // Vectorized loop: process 4 doubles at a time
.Lvec_loop:
    // Load A[i*m + k] and A[j*m + k] for next 4 elements
    movq    %r8, %rbx
    imulq   %rsi, %rbx          // i*m
    addq    %r12, %rbx          // + k
    leaq    (%rcx,%rbx,8), %r13 // &A[i*m+k]

    movq    %r9, %rbx
    imulq   %rsi, %rbx          // j*m
    addq    %r12, %rbx          // + k
    leaq    (%rcx,%rbx,8), %r14 // &A[j*m+k]

    // Load 4 doubles from each
    vmovupd (%r13), %ymm0       // A[i][k..k+3]
    vmovupd (%r14), %ymm1       // A[j][k..k+3]

    // Multiply and add to sum
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6

    // Advance k by 4
    addq    $4, %r12
    subq    $4, %r11
    cmpq    $4, %r11
    jge     .Lvec_loop

    // Reduce ymm6 to scalar sum (horizontal add)
    vzeroupper
    vhaddpd  %ymm6, %ymm6, %ymm6
    vhaddpd  %ymm6, %ymm6, %ymm6
    vmovsd   %xmm6, %xmm5        // sum = low 64 bits of ymm6

    // If any remainder (m % 4 != 0), handle scalar
    cmpq    $0, %r11
    je      .Lafter_dot

.Lscalar_loop:
    // Compute A[i*m+k] * A[j*m+k] and add
    movq    %r8, %rbx
    imulq   %rsi, %rbx
    addq    %r12, %rbx
    leaq    (%rcx,%rbx,8), %r13

    movq    %r9, %rbx
    imulq   %rsi, %rbx
    addq    %r12, %rbx
    leaq    (%rcx,%rbx,8), %r14

    vmovsd  (%r13), %xmm0
    vmovsd  (%r14), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5

    incq    %r12
    decq    %r11
    jnz     .Lscalar_loop

.Lafter_dot:
    // Now sum in xmm5 = dot product of row i and row j
    // Compute alpha * sum + beta * C[i,j]
    vmovsd  -8(%rbp), %xmm0    // alpha
    vmulsd  %xmm0, %xmm5, %xmm5 // alpha * dot

    vmovsd  -16(%rbp), %xmm1   // beta
    vmulsd  %xmm1, %xmm7, %xmm2 // beta * C[i,j]
    vaddsd  %xmm2, %xmm5, %xmm5 // result

    // Store result back to C[i*n+j]
    vmovsd  %xmm5, (%r10)

    // Next j
    incq    %r9
    jmp     .Lcol_loop

.Lnext_row:
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    // Restore and return
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size syrk, .-syrk
