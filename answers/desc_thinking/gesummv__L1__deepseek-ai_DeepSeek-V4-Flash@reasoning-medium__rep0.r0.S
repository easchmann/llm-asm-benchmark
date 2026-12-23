/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * Computes for each row i:
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = sum_j B[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * y[i]
 *
 * Uses AVX for 4‑double vectorization with scalar tail.
 */
    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    // Save callee-saved registers and adjust stack
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp               // Keep stack aligned, also can store alpha/beta

    // Save alpha and beta in volatile vector registers (we will not call anything)
    movsd   %xmm0, %xmm14           // alpha
    movsd   %xmm1, %xmm15           // beta

    // Move arguments to callee-saved registers / usable registers
    movq    %rdi, %r12              // n
    movq    %rsi, %rbx              // A
    movq    %rdx, %rbp              // B
    movq    %rcx, %r14              // tmp
    movq    %r8,  %r13              // x
    movq    %r9,  %r15              // y

    xorl    %r8d, %r8d              // i = 0
    testq   %r12, %r12              // n == 0? (n >= 1 per spec, but safe)
    jz      .Lend

.Lrow_loop:
    // Compute row offset = i * n
    movq    %r8, %rax
    imulq   %r12, %rax

    // Pointers to row i
    leaq    (%rbx,%rax,8), %rsi     // rowA = A + i*n*8
    leaq    (%rbp,%rax,8), %rdx     // rowB = B + i*n*8
    leaq    (%r14,%r8,8), %rcx      // tmp_ptr = tmp + i*8
    leaq    (%r15,%r8,8), %rdi      // y_ptr   = y   + i*8

    // Vector and scalar loop setup
    movq    %r12, %r9               // n
    andq    $3, %r9                 // remainder = n % 4
    movq    %r12, %r10
    subq    %r9, %r10               // n - remainder
    shrq    $2, %r10                // number of 4‑double chunks

    // Initialize vector accumulators for sumA and sumB
    vxorpd  %ymm2, %ymm2, %ymm2     // sumA_vec = 0
    vxorpd  %ymm3, %ymm3, %ymm3     // sumB_vec = 0

    xorl    %r11d, %r11d            // column offset in elements

    // Process vector chunks (4 doubles at a time)
    testq   %r10, %r10
    jz      .Lvec_done

.Lvec_loop:
    vmovupd (%r13,%r11,8), %ymm4    // x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5    // A[i][j..j+3]
    vmovupd (%rdx,%r11,8), %ymm6    // B[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5     // A*x
    vmulpd  %ymm4, %ymm6, %ymm6     // B*x
    vaddpd  %ymm5, %ymm2, %ymm2     // sumA += A*x
    vaddpd  %ymm6, %ymm3, %ymm3     // sumB += B*x
    addq    $4, %r11
    decq    %r10
    jnz     .Lvec_loop

.Lvec_done:
    // Horizontal reduction of sumA vector to scalar
    vextractf128 $1, %ymm2, %xmm8   // high 128 bits
    vextractf128 $0, %ymm2, %xmm9   // low  128 bits
    vaddpd  %xmm8, %xmm9, %xmm8     // [a0+a2, a1+a3]
    vhaddpd %xmm8, %xmm8, %xmm8     // [sumA, sumA]
    vmovsd  %xmm8, %xmm10           // sumA_scalar

    // Horizontal reduction of sumB vector
    vextractf128 $1, %ymm3, %xmm8
    vextractf128 $0, %ymm3, %xmm9
    vaddpd  %xmm8, %xmm9, %xmm8
    vhaddpd %xmm8, %xmm8, %xmm8
    vmovsd  %xmm8, %xmm11           // sumB_scalar

    // Process remainder (0..3) elements
    testq   %r9, %r9
    jz      .Lscalar_done

.Lscalar_loop:
    vmovsd  (%r13,%r11,8), %xmm4    // x[j]
    vmovsd  (%rsi,%r11,8), %xmm5    // A[i][j]
    vmovsd  (%rdx,%r11,8), %xmm6    // B[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5     // A*x
    vmulsd  %xmm4, %xmm6, %xmm6     // B*x
    vaddsd  %xmm5, %xmm10, %xmm10   // sumA += ...
    vaddsd  %xmm6, %xmm11, %xmm11   // sumB += ...
    incq    %r11
    decq    %r9
    jnz     .Lscalar_loop

.Lscalar_done:
    // tmp[i] = sumA
    vmovsd  %xmm10, (%rcx)

    // y[i] = alpha * sumA + beta * sumB
    vmulsd  %xmm14, %xmm10, %xmm12  // alpha * sumA
    vmulsd  %xmm15, %xmm11, %xmm13  // beta  * sumB
    vaddsd  %xmm12, %xmm13, %xmm12  // result
    vmovsd  %xmm12, (%rdi)

    // Increment row counter
    incq    %r8
    cmpq    %r12, %r8
    jl      .Lrow_loop

.Lend:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gesummv, .-gesummv
