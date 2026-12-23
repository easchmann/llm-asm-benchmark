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

    // Move alpha and beta into vector registers (XMM)
    movsd %xmm0, %xmm8       // alpha (XMM)
    movsd %xmm1, %xmm9       // beta (XMM)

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
    vxorpd %ymm10, %ymm10, %ymm10   // sumA (4 doubles)
    vxorpd %ymm11, %ymm11, %ymm11   // sumB (4 doubles)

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

    // Load 4 A values and compute A*x
    vmovupd (%rdx,%r8,8), %ymm1     // A[i][j..j+3]
    vmulpd %ymm0, %ymm1, %ymm1      // A*x
    vaddpd %ymm1, %ymm10, %ymm10    // accumulate

    // Load 4 B values and compute B*x
    vmovupd (%rcx,%r8,8), %ymm2     // B[i][j..j+3]
    vmulpd %ymm0, %ymm2, %ymm2      // B*x
    vaddpd %ymm2, %ymm11, %ymm11    // accumulate

    addq $4, %r8
    jmp .Lcol_loop

.Lscalar:
    // Handle remaining elements scalar (up to 3)
    cmpq %r12, %r8
    jge .Lcol_done
    
    // Scalar load and accumulate A*x
    movsd (%rbx,%r8,8), %xmm0
    movsd (%rdx,%r8,8), %xmm1
    mulsd %xmm0, %xmm1
    vcvtsi2sd %r8, %xmm2, %xmm2  // placeholder to avoid conflict
    addsd %xmm1, %xmm10
    
    // Scalar accumulate B*x
    movsd (%rcx,%r8,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm11

    incq %r8
    jmp .Lscalar

.Lcol_done:
    // Reduce the vector accumulators to scalars
    // First: horizontal add of pairs
    vhaddpd %ymm10, %ymm10, %ymm10   // [a0+a1, a2+a3, a0+a1, a2+a3]
    vhaddpd %ymm11, %ymm11, %ymm11   // [b0+b1, b2+b3, b0+b1, b2+b3]
    
    // Extract the two halves and add them
    vperm2f128 $1, %ymm10, %ymm10, %ymm1
    vaddpd %ymm10, %ymm1, %ymm10     // [sumA, sumA, sumA, sumA]
    
    vperm2f128 $1, %ymm11, %ymm11, %ymm1
    vaddpd %ymm11, %ymm1, %ymm11     // [sumB, sumB, sumB, sumB]

    // Extract the first double from each
    vmovq %xmm10, %rax               // low 64 bits of sumA
    movq %rax, (%r15,%r11,8)         // store tmp[i]
    
    vmovq %xmm11, %rax               // low 64 bits of sumB
    movq %rax, %rcx                  // save sumB

    // Compute y[i] = alpha * tmp[i] + beta * sumB
    vmovq %xmm10, %xmm0              // tmp[i] in xmm0
    vmovq %rcx, %xmm1                // sumB in xmm1
    
    vmulsd %xmm8, %xmm0, %xmm2       // alpha * tmp
    vmulsd %xmm9, %xmm1, %xmm3       // beta * sumB
    vaddsd %xmm2, %xmm3, %xmm4       // y[i]
    
    // Store y[i]
    vmovq %xmm4, %rax
    movq %rax, (%r10,%r11,8)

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
