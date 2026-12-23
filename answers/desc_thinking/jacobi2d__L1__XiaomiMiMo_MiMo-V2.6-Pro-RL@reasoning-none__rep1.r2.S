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
    movq    %rax, %xmm15
    // Convert bit pattern to double in xmm15
    // Use movsd from memory instead
    // We'll use a stack temporary
    subq    $8, %rsp
    movabsq $0x3FC999999999999A, %rax
    movq    %rax, (%rsp)
    movsd   (%rsp), %xmm15
    addq    $8, %rsp

    // Outer tsteps loop
.Ltsteps_outer:
    // --- Pass 1: B[i][j] <- 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j]) ---

    movq    $1, %rbx        // i = 1

.Lloop_i_A:
    cmpq    %rsi, %rbx
    jge     .LpassB

    // Compute row base pointer for A[i]
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%rdx,%rax,8), %r14    // r14 = &A[i][0]
    // &A[i-1][0] = r14 - n*8
    leaq    (%r14,%rsi,8), %r8     // r8 = &A[i+1][0]
    movq    %rsi, %rax
    shl$    $3, %rax
    subq    %rax, %r14             // Hmm careful: let's recalc cleanly

    // Recompute properly
    // r14 = &A[i][0]
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%rdx,%rax,8), %r14
    // r15 = &A[i-1][0]
    movq    %r14, %r15
    movq    %rsi, %rax
    shlq    $3, %rax
    subq    %rax, %r15
    // r8 = &A[i+1][0]
    addq    %rax, %r8   // reset r8
    // Actually compute r8 fresh:
    movq    %r14, %r8
    addq    %rax, %r8

    movq    $1, %r12        // j = 1

.Lloop_j_A:
    movq    %rsi, %r13
    decq    %r13
    cmpq    %r13, %r12
    jge     .Lend_i_A

    // Load A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
    movsd   (%r14,%r12,8), %xmm0
    addsd   -8(%r14,%r12,8), %xmm0
    addsd   8(%r14,%r12,8), %xmm0
    addsd   (%r8,%r12,8), %xmm0
    addsd   (%r15,%r12,8), %xmm0
    mulsd   %xmm15, %xmm0

    // Store to B[i][j]
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r13
    movsd   %xmm0, (%r13,%r12,8)

    incq    %r12
    jmp     .Lloop_j_A

.Lend_i_A:
    incq    %rbx
    jmp     .Lloop_i_A

.LpassB:
    // --- Pass 2: A[i][j] <- 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j]) ---

    movq    $1, %rbx

.Lloop_i_B:
    cmpq    %rsi, %rbx
    jge     .Lnext_step

    // row pointers into B
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r14
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %r14, %r15
    subq    %rax, %r15
    movq    %r14, %r8
    addq    %rax, %r8

    movq    $1, %r12

.Lloop_j_B:
    movq    %rsi, %r13
    decq    %r13
    cmpq    %r13, %r12
    jge     .Lend_i_B

    movsd   (%r14,%r12,8), %xmm0
    addsd   -8(%r14,%r12,8), %xmm0
    addsd   8(%r14,%r12,8), %xmm0
    addsd   (%r8,%r12,8), %xmm0
    addsd   (%r15,%r12,8), %xmm0
    mulsd   %xmm15, %xmm0

    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%rdx,%rax,8), %r13
    movsd   %xmm0, (%r13,%r12,8)

    incq    %r12
    jmp     .Lloop_j_B

.Lend_i_B:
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
