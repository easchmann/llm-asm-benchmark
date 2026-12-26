    .text
    .globl gesummv
    .type gesummv, @function

// void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
// rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp   // align stack

    // Copy alpha and beta to GPR-accessible regs (not needed for SSE but for clarity)
    movsd  %xmm0, -8(%rbp)   // store alpha on stack
    movsd  %xmm1, -16(%rbp)  // store beta on stack

    // t0 = n, t1 = n (for loop counters)
    mov    %rdi, %r10         // n
    test   %r10, %r10
    jle    .Ldone             // if n <= 0, do nothing

    // Loop over rows i = 0 .. n-1
    xor    %r12, %r12         // i = 0
.Lrow_loop:
    // Compute dot product A[i,:] * x   -> tmp[i]
    // Compute dot product B[i,:] * x  -> accumulate into y[i]

    // Base addresses:
    // A_row = A + i*n
    // B_row = B + i*n
    mov    %r10, %rax
    imul   %r12, %rax         // i*n
    lea    (%rsi,%rax,8), %r13 // A_row
    lea    (%rdx,%rax,8), %r14 // B_row

    // tmp[i] = 0
    xorpd  %xmm2, %xmm2       // sumA = 0
    xorpd  %xmm3, %xmm3       // sumB = 0

    // j = 0
    xor    %r11, %r11

    // Check if n >= 4 for vectorization
    mov    %r10, %rbx
    and    $~3, %rbx          // n_align = n & ~3
    test   %rbx, %rbx
    jz     .Lscalar_rest

    // Unrolled vector loop: process 4 elements at a time
    mov    %rbx, %rcx         // counter for vector loop
    xor    %r15, %r15         // j = 0
.Lvec_loop:
    vmovupd (%r13,%r15,8), %ymm4    // A[i, j..j+3]
    vmovupd (%r14,%r15,8), %ymm5    // B[i, j..j+3]
    vmovupd (%r8,%r15,8), %ymm6     // x[j..j+3]

    vmulpd  %ymm6, %ymm4, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2     // sumA += A_ij * x_j

    vmulpd  %ymm6, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3     // sumB += B_ij * x_j

    add    $4, %r15
    cmp    %rbx, %r15
    jl     .Lvec_loop

    // Horizontal reduce ymm2 -> xmm2 (sumA), ymm3 -> xmm3 (sumB)
    vextractf128 $1, %ymm2, %xmm4
    addpd   %xmm4, %xmm2           // low + high
    vmovddup %xmm2, %xmm4
    addpd   %xmm4, %xmm2           // add even/odd
    vmovhlps %xmm2, %xmm2, %xmm4
    addpd   %xmm4, %xmm2           // final scalar in xmm2[0]

    vextractf128 $1, %ymm3, %xmm4
    addpd   %xmm4, %xmm3
    vmovddup %xmm3, %xmm4
    addpd   %xmm4, %xmm3
    vmovhlps %xmm3, %xmm3, %xmm4
    addpd   %xmm4, %xmm3

    // Set j to aligned count
    mov    %rbx, %r11

.Lscalar_rest:
    // Handle remaining j < n_align .. n-1 (scalar)
    cmp    %r11, %r10
    jge    .Lafter_scalar
.Lscalar_loop:
    movsd  (%r13,%r11,8), %xmm4    // A[i,j]
    movsd  (%r14,%r11,8), %xmm5    // B[i,j]
    movsd  (%r8,%r11,8), %xmm6     // x[j]

    mulsd  %xmm6, %xmm4
    addsd  %xmm4, %xmm2            // sumA += A*x

    mulsd  %xmm6, %xmm5
    addsd  %xmm5, %xmm3            // sumB += B*x

    inc    %r11
    cmp    %r10, %r11
    jl     .Lscalar_loop

.Lafter_scalar:
    // tmp[i] = alpha * sumA
    movsd  -8(%rbp), %xmm0        // alpha
    mulsd  %xmm2, %xmm0
    movsd  %xmm0, (%rcx,%r12,8)   // tmp[i]

    // y[i] = beta * sumB
    movsd  -16(%rbp), %xmm1       // beta
    mulsd  %xmm3, %xmm1
    movsd  %xmm1, (%r9,%r12,8)    // y[i]

    // Next row
    inc    %r12
    cmp    %r10, %r12
    jl     .Lrow_loop

.Ldone:
    vzeroupper
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size gesummv, .-gesummv
