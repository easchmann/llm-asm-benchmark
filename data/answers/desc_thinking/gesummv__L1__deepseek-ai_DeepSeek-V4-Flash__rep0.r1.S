    .text
    .globl gesummv
    .type gesummv, @function

// void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
// System V: rdi=n, xmm0=alpha, xmm1=beta, rcx=A, r8=B, r9=tmp, stack[0]=x, stack[8]=y

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp          // align stack

    movq    %rdi, %r10         // n
    movsd   %xmm0, -8(%rbp)    // save alpha
    movsd   %xmm1, -16(%rbp)   // save beta
    
    // Load x and y pointers from stack (after rbp, return address, 5 pushes, sub)
    // Stack layout: [rbp+16]=return addr, [rbp+24]=x, [rbp+32]=y
    movq    24(%rbp), %r11     // x
    movq    32(%rbp), %r12     // y

    // Broadcast alpha and beta to vector registers
    vbroadcastsd -8(%rbp), %ymm10   // ymm10 = alpha
    vbroadcastsd -16(%rbp), %ymm11  // ymm11 = beta

    // Main loop over rows
    xorl    %r13d, %r13d       // i = 0

.Lrow_loop:
    cmpq    %r10, %r13
    jge     .Ldone

    // Compute row offset: i*n
    movq    %r13, %r14
    imulq   %r10, %r14         // r14 = i*n

    // tmp[i] = sum(A[i][j] * x[j])
    // y[i]   = sum(B[i][j] * x[j])
    vxorpd  %ymm0, %ymm0, %ymm0  // sumA = 0
    vxorpd  %ymm1, %ymm1, %ymm1  // sumB = 0
    xorl    %ebx, %ebx           // j = 0

.Lcol_loop:
    cmpq    %r10, %rbx
    jge     .Lcol_done

    // Process 4 elements at a time (assuming n % 4 == 0)
    // For simplicity, handle the scalar loop for arbitrary n
    
    // Load x[j]
    movsd   (%r11,%rbx,8), %xmm2
    // Load A[i][j]
    movsd   (%rcx,%r14,8), %xmm3
    leaq    (%rcx,%r14,8), %rax
    movsd   (%rax,%rbx,8), %xmm3
    // Load B[i][j]  
    leaq    (%r8,%r14,8), %rax
    movsd   (%rax,%rbx,8), %xmm4

    // Multiply and accumulate
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0        // sumA += A*x
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm1        // sumB += B*x

    incq    %rbx                // j++
    jmp     .Lcol_loop

.Lcol_done:
    // Store tmp[i]
    movsd   %xmm0, (%r9,%r13,8)

    // Compute y[i] = alpha*tmp[i] + beta*sumB
    mulsd   -8(%rbp), %xmm0     // alpha*tmp[i]
    mulsd   -16(%rbp), %xmm1    // beta*sumB
    addsd   %xmm1, %xmm0        // result
    movsd   %xmm0, (%r12,%r13,8) // store y[i]

    // Update i
    incq    %r13
    jmp     .Lrow_loop

.Ldone:
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gesummv, .-gesummv
