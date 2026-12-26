    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    // rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Check n >= 3 and tsteps >= 1
    cmpq    $3, %rsi
    jl      .Lexit
    cmpq    $1, %rdi
    jl      .Lexit

    // Load 0.2 constant
    movabsq $0x3FC999999999999A, %rax
    movq    %rax, -8(%rsp)      // use red zone or stack
    movsd   -8(%rsp), %xmm15

    // Row stride in bytes = n * 8
    movq    %rsi, %r13
    shlq    $3, %r13

    // Outer tsteps loop
.Ltsteps_outer:
    // --- Pass 1: B[i][j] <- 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j]) ---

    // For i=1: ptr1 = &A[i][0], ptr2 = &A[i-1][0], ptr3 = &A[i+1][0]
    leaq    (%rdx,%r13), %r14   // r14 = &A[1][0]
    movq    %rdx, %r15          // r15 = &A[0][0]
    leaq    (%rdx,%r13,2), %r8  // r8  = &A[2][0]
    movq    $1, %rbx            // i = 1

.Lloop_i_A:
    cmpq    %rsi, %rbx
    jge     .LpassB

    movq    %rcx, %r9
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r9  // r9 = &B[i][0]

    movq    $1, %r12            // j = 1

.Lloop_j_A:
    testq   %r12, %r12
    jle     .Lend_j_A           // j < 1? exit inner loop
    movq    %rsi, %rax
    decq    %rax                // rax = n-1
    cmpq    %rax, %r12
    jge     .Lend_j_A           // j >= n-1? exit inner loop

    // Load 5 values and sum
    movsd   (%r14,%r12,8), %xmm0    // A[i][j]
    addsd   -8(%r14,%r12,8), %xmm0  // A[i][j-1]
    addsd   8(%r14,%r12,8), %xmm0   // A[i][j+1]
    addsd   (%r8,%r12,8), %xmm0     // A[i+1][j]
    addsd   (%r15,%r12,8), %xmm0    // A[i-1][j]
    mulsd   %xmm15, %xmm0           // * 0.2

    // Store to B[i][j]
    movsd   %xmm0, (%r9,%r12,8)

    incq    %r12
    jmp     .Lloop_j_A

.Lend_j_A:
    // Advance row pointers
    addq    %r13, %r15      // r15 -> &A[i][0]
    addq    %r13, %r14      // r14 -> &A[i+1][0]
    addq    %r13, %r8       // r8  -> &A[i+2][0]
    incq    %rbx
    jmp     .Lloop_i_A

.LpassB:
    // --- Pass 2: A[i][j] <- 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j]) ---

    leaq    (%rcx,%r13), %r14   // r14 = &B[1][0]
    movq    %rcx, %r15          // r15 = &B[0][0]
    leaq    (%rcx,%r13,2), %r8  // r8  = &B[2][0]
    movq    $1, %rbx            // i = 1

.Lloop_i_B:
    cmpq    %rsi, %rbx
    jge     .Lnext_step

    movq    %rdx, %r9
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%rdx,%rax,8), %r9  // r9 = &A[i][0]

    movq    $1, %r12            // j = 1

.Lloop_j_B:
    testq   %r12, %r12
    jle     .Lend_j_B           // j < 1? exit inner loop
    movq    %rsi, %rax
    decq    %rax                // rax = n-1
    cmpq    %rax, %r12
    jge     .Lend_j_B           // j >= n-1? exit inner loop

    movsd   (%r14,%r12,8), %xmm0    // B[i][j]
    addsd   -8(%r14,%r12,8), %xmm0  // B[i][j-1]
    addsd   8(%r14,%r12,8), %xmm0   // B[i][j+1]
    addsd   (%r8,%r12,8), %xmm0     // B[i+1][j]
    addsd   (%r15,%r12,8), %xmm0    // B[i-1][j]
    mulsd   %xmm15, %xmm0           // * 0.2

    movsd   %xmm0, (%r9,%r12,8)

    incq    %r12
    jmp     .Lloop_j_B

.Lend_j_B:
    addq    %r13, %r15
    addq    %r13, %r14
    addq    %r13, %r8
    incq    %rbx
    jmp     .Lloop_i_B

.Lnext_step:
    decq    %rdi
    jg      .Ltsteps_outer

.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d
