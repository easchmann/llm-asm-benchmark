.text
.globl gesummv
.type gesummv, @function

// void gesummv(long n, double alpha, double beta,
//              const double *A, const double *B, double *tmp,
//              const double *x, double *y)
// rdi = n, xmm0 = alpha, xmm1 = beta,
// rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
    pushq %rbp
    movq %rsp, %rbp

    // Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Move arguments to safe registers
    movq %rdi, %r12          // n
    movq %rsi, %r13          // A
    movq %rdx, %r14          // B
    movq %rcx, %r15          // tmp
    movq %r8,  %rbx          // x
    movq %r9,  %r10          // y

    // Move alpha and beta into vector registers
    vmovsd %xmm0, %xmm8      // alpha
    vmovsd %xmm1, %xmm9      // beta

    // We'll loop over rows i = 0 .. n-1
    xorl %r11d, %r11d        // i = 0

.Lrow_loop:
    cmpq %r12, %r11
    jge .Ldone

    // Compute offset for row i: i * n
    movq %r11, %rax
    imulq %r12, %rax         // rax = i * n

    leaq (%r13,%rax,8), %rdx // row pointer for A
    leaq (%r14,%rax,8), %rcx // row pointer for B

    // Initialize accumulators for tmp and y (double)
    vxorpd %xmm10, %xmm10, %xmm10   // sumA
    vxorpd %xmm11, %xmm11, %xmm11   // sumB

    // Loop over columns j = 0 .. n-1, vectorized by 4
    xorl %r8d, %r8d          // j = 0

.Lcol_loop:
    cmpq %r12, %r8
    jge .Lcol_done

    // Check if we can do 4 elements at once
    movq %r12, %rax
    subq %r8, %rax           // remaining = n - j
    cmpq $4, %rax
    jl .Lscalar

    // Load 4 x values
    vmovupd (%rbx,%r8,8), %ymm0     // x[j..j+3]

    // Load 4 A values
    vmovupd (%rdx,%r8,8), %ymm1     // A[i][j..j+3]
    vmulpd %ymm0, %ymm1, %ymm1      // A*x
    vaddpd %ymm1, %ymm10, %ymm10    // accumulate

    // Load 4 B values
    vmovupd (%rcx,%r8,8), %ymm2     // B[i][j..j+3]
    vmulpd %ymm0, %ymm2, %ymm2      // B*x
    vaddpd %ymm2, %ymm11, %ymm11    // accumulate

    addq $4, %r8
    jmp .Lcol_loop

.Lscalar:
    // Handle remaining elements scalar
    movsd (%rbx,%r8,8), %xmm0
    movsd (%rdx,%r8,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm10

    movsd (%rcx,%r8,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm11

    incq %r8
    jmp .Lcol_loop

.Lcol_done:
    // Reduce the vector accumulators to scalars
    vhaddpd %ymm10, %ymm10, %ymm10
    vhaddpd %ymm11, %ymm11, %ymm11
    vperm2f128 $1, %ymm10, %ymm10, %ymm3
    vaddpd %ymm10, %ymm3, %ymm10
    vperm2f128 $1, %ymm11, %ymm11, %ymm3
    vaddpd %ymm11, %ymm3, %ymm11

    // Extract lower 64-bit of ymm10 and ymm11 into xmm
    vmovsd %xmm10, %xmm0    // tmp[i]
    vmovsd %xmm11, %xmm1    // sumB

    // Store tmp[i]
    movq %r15, %rax
    movq %r11, %rcx
    movsd %xmm0, (%rax,%rcx,8)

    // Compute y[i] = alpha * tmp[i] + beta * sumB
    vmulsd %xmm8, %xmm0, %xmm2     // alpha * tmp
    vmulsd %xmm9, %xmm1, %xmm3     // beta * sumB
    vaddsd %xmm2, %xmm3, %xmm4     // y[i]

    // Store y[i]
    movq %r10, %rax
    movsd %xmm4, (%rax,%r11,8)

    incq %r11
    jmp .Lrow_loop

.Ldone:
    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv
