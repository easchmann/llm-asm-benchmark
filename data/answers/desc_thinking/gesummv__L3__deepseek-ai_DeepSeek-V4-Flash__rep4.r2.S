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
    sub    $16, %rsp

    // Store alpha and beta on stack
    movsd  %xmm0, -8(%rbp)   // alpha
    movsd  %xmm1, -16(%rbp)  // beta

    mov    %rdi, %r10        // r10 = n
    test   %r10, %r10
    jle    .Ldone

    xor    %r12, %r12        // r12 = i (row index)

.Lrow_loop:
    // Compute row offset = i*n
    mov    %r10, %rax
    imul   %r12, %rax
    lea    (%rsi,%rax,8), %r13    // A_row = A + i*n*8
    lea    (%rdx,%rax,8), %r14    // B_row = B + i*n*8

    // Initialize sums
    xorpd  %xmm2, %xmm2     // sumA
    xorpd  %xmm3, %xmm3     // sumB

    xor    %r11, %r11       // j = 0

    // Vectorized loop: process 4 elements at a time
    mov    %r10, %r15
    and    $~3, %r15        // r15 = n & ~3 (number of vector elements)

    test   %r15, %r15
    jz     .Lskip_vector

.Lvec_loop:
    vmovupd (%r13,%r11,8), %ymm4    // A[i, j..j+3]
    vmovupd (%r14,%r11,8), %ymm5    // B[i, j..j+3]
    vmovupd (%r8,%r11,8), %ymm6     // x[j..j+3]

    vmulpd  %ymm6, %ymm4, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2     // sumA += A_ij * x_j

    vmulpd  %ymm6, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3     // sumB += B_ij * x_j

    add    $4, %r11
    cmp    %r15, %r11
    jl     .Lvec_loop

    // Horizontal reduce sumA (ymm2) -> scalar in xmm2[0]
    vextractf128 $1, %ymm2, %xmm4
    addpd   %xmm4, %xmm2
    vmovddup %xmm2, %xmm4
    addpd   %xmm4, %xmm2
    vmovhlps %xmm2, %xmm2, %xmm4
    addpd   %xmm4, %xmm2

    // Horizontal reduce sumB (ymm3) -> scalar in xmm3[0]
    vextractf128 $1, %ymm3, %xmm4
    addpd   %xmm4, %xmm3
    vmovddup %xmm3, %xmm4
    addpd   %xmm4, %xmm3
    vmovhlps %xmm3, %xmm3, %xmm4
    addpd   %xmm4, %xmm3

.Lskip_vector:
    // Handle remaining elements j = r11..n-1
    cmp    %r11, %r10
    jle    .Lafter_scalar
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
    movsd  -8(%rbp), %xmm0
    mulsd  %xmm2, %xmm0
    movsd  %xmm0, (%rcx,%r12,8)   // tmp[i]

    // y[i] = beta * sumB  
    movsd  -16(%rbp), %xmm1
    mulsd  %xmm3, %xmm1
    movsd  %xmm1, (%r9,%r12,8)    // y[i]

    inc    %r12
    cmp    %r10, %r12
    jl     .Lrow_loop

.Ldone:
    vzeroupper
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size gesummv, .-gesummv
