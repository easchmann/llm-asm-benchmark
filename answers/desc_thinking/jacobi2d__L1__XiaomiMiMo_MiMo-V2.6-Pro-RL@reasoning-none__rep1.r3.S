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

    // Allocate stack temporary for the 0.2 constant
    subq    $8, %rsp
    movabsq $0x3FC999999999999A, %rax
    movq    %rax, (%rsp)
    movsd   (%rsp), %xmm15
    addq    $8, %rsp

    // Row stride in bytes = n * 8
    movq    %rsi, %r13
    shlq    $3, %r13

    // Outer tsteps loop
.Ltsteps_outer:
    // --- Pass 1: B[i][j] <- 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][1]) ---

    movq    $1, %rbx        // i = 1
    imulq   %rsi, %rbx
    leaq    (%rdx,%rbx,8), %r14    // r14 = &A[1][0]
    movq    %r14, %r15
    subq    %r13, %r15             // r15 = &A[0][0]
    leaq    (%r14,%r13), %r8       // r8  = &A[2][0] (= A[i+1] initially)
    // rbx was set to row index for A; we need current i later for B writes
    movq    $1, %rbx               // i = 1

.Lloop_i_A:
    cmpq    %rsi, %rbx
    jge     .LpassB

    movq    $1, %r12        // j = 1

.Lloop_j_A:
    movq    %rsi, %rax
    decq    %rax
    cmpq    %rax, %r12
    jge     .Lend_i_A

    // Load A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
    movsd   (%r14,%r12,8), %xmm0
    addsd   -8(%r14,%r12,8), %xmm0
    addsd   8(%r14,%r12,8), %xmm0
    addsd   (%r8,%r12,8), %xmm0
    addsd   (%r15,%r12,8), %xmm0
    mulsd   %xmm15, %xmm0

    // Store to B[i][j]: compute &B[i][0] on the fly
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %rax
    movsd   %xmm0, (%rax,%r12,8)

    incq    %r12
    jmp     .Lloop_j_A

.Lend_i_A:
    // Advance row pointers for next i (i+1)
    addq    %r13, %r15      // r15 -> &A[i][0]
    addq    %r13, %r14      // r14 -> &A[i+1][0]
    addq    %r13, %r8       // r8  -> &A[i+2][0]
    // Fix r15 and r8 to be relative to new i:
    // Actually we want: r14 = &A[i_new][0], r15 = &A[i_new-1][0], r8 = &A[i_new+1][0]
    // After adds: r14=old_i+1, r15=old_i, r8=old_i+2 → correct!
    incq    %rbx
    jmp     .Lloop_i_A

.LpassB:
    // --- Pass 2: A[i][j] <- 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j]) ---

    movq    $1, %rbx                // i = 1
    imulq   %rsi, %rbx
    leaq    (%rcx,%rbx,8), %r14     // r14 = &B[1][0]
    movq    %r14, %r15
    subq    %r13, %r15              // r15 = &B[0][0]
    leaq    (%r14,%r13), %r8        // r8  = &B[2][0]
    movq    $1, %rbx                // i = 1

.Lloop_i_B:
    cmpq    %rsi, %rbx
    jge     .Lnext_step

    movq    $1, %r12                // j = 1

.Lloop_j_B:
    movq    %rsi, %rax
    decq    %rax
    cmpq    %rax, %r12
    jge     .Lend_i_B

    movsd   (%r14,%r12,8), %xmm0
    addsd   -8(%r14,%r12,8), %xmm0
    addsd   8(%r14,%r12,8), %xmm0
    addsd   (%r8,%r12,8), %xmm0
    addsd   (%r15,%r12,8), %xmm0
    mulsd   %xmm15, %xmm0

    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%rdx,%rax,8), %rax
    movsd   %xmm0, (%rax,%r12,8)

    incq    %r12
    jmp     .Lloop_j_B

.Lend_i_B:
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
