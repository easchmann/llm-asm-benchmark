    .text
    .globl gesummv
    .type gesummv, @function

// void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
// rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = B, r9 = tmp, rsp+8 = x, rsp+16 = y

gesummv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          // align stack

    movq    %rdi, %r10        // n
    movsd   %xmm0, %xmm8      // alpha
    movsd   %xmm1, %xmm9      // beta
    
    // Load x pointer and y pointer from stack
    movq    48(%rsp), %r11    // x (after pushes + sub)
    movq    56(%rsp), %r12    // y

    // Broadcast alpha and beta to vector registers
    vbroadcastsd %xmm8, %ymm10   // ymm10 = alpha
    vbroadcastsd %xmm9, %ymm11   // ymm11 = beta

    // Main loop over rows
    xorl    %r13d, %r13d      // i = 0
    movq    %r10, %r15        // save n

.Lrow_loop:
    cmpq    %r10, %r13
    jge     .Ldone

    // Compute row offset: i*n
    imulq   %r10, %r13, %r14  // r14 = i*n

    // tmp[i] = sum(A[i][j] * x[j])
    // y[i]   = sum(B[i][j] * x[j])
    vxorpd  %ymm0, %ymm0, %ymm0  // sumA = 0
    vxorpd  %ymm1, %ymm1, %ymm1  // sumB = 0
    xorl    %ebx, %ebx           // j = 0

.Lcol_loop:
    cmpq    %r10, %rbx
    jge     .Lcol_done

    // Load x[j] and x[j+1..j+3] (unaligned)
    vmovupd (%r11,%rbx,8), %ymm2   // x[j:j+3]
    
    // Load A[i][j:j+3]
    leaq    (%rcx,%r14,8), %rax     // address of A[i]
    vmovupd (%rax,%rbx,8), %ymm3   // A[i][j:j+3]
    
    // Load B[i][j:j+3]
    leaq    (%r8,%r14,8), %rax      // address of B[i]
    vmovupd (%rax,%rbx,8), %ymm4   // B[i][j:j+3]

    // Multiply and accumulate
    vfmadd231pd %ymm3, %ymm2, %ymm0   // sumA += A*x
    vfmadd231pd %ymm4, %ymm2, %ymm1   // sumB += B*x

    addq    $4, %rbx                 // j += 4
    jmp     .Lcol_loop

.Lcol_done:
    // Horizontal add sumA -> scalar
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0      // combine high/low
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     // sumA in xmm0[0]

    vextractf128 $1, %ymm1, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm1      // combine high/low
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1     // sumB in xmm1[0]

    // Store tmp[i]
    movsd   %xmm0, (%r9,%r13,8)

    // Compute y[i] = alpha*tmp[i] + beta*sumB
    mulsd   %xmm8, %xmm0            // alpha*tmp[i]
    mulsd   %xmm9, %xmm1            // beta*sumB
    addsd   %xmm1, %xmm0            // result
    movsd   %xmm0, (%r12,%r13,8)    // store y[i]

    // Update i
    addq    $1, %r13
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gesummv, .-gesummv
