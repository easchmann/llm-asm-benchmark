    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    // Arguments (System V):
    // rdi = tsteps
    // rsi = n
    // rdx = double* A
    // rcx = double* B
    pushq   rbp
    movq    rsp, rbp
    pushq   rbx
    pushq   r12
    pushq   r13
    pushq   r14
    pushq   r15

    cmpq    $3, rsi
    jl      .Lexit

    cmpq    $1, rdi
    jl      .Lexit

    // Load 0.2
    movq    rax, 0x3FC999999999999A
    movq    xmm15, rax
    movsd   xmm15, xmm15

    // Main tsteps loop
.Ltsteps_outer:
    // B[i][j] <- 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])

    // i = 1
    movq    rbx, 1              // Outer loop i

.Lloop_i_A:
    cmpq    rbx, rsi
    jnl     .Ldark_A

    // j = 1
    movq    r12, 1              // Inner loop j

.Lloop_j_A:
    movq    r13, rsi
    decq    r13                 // n - 1
    cmpq    r12, r13
    jnl     .Lend_j_A

    // A_ptr = A + i * n * 8
    movq    rax, rbx
    imulq   rax, rsi
    shl     $3, rax
    addq    rdx, rax            // rax = &A[i][0]

    // Curr: A[i][j]
    leaq    r14, [rax + r12*8]

    // Prev row: A[i-1][j]
    movq    r15, rax
    subq    rsi, r15
    shl     $3, r15
    addq    rdx, r15
    leaq    r15, [r15 + r12*8]

    // Next row: A[i+1][j]
    movq    r8, rax
    addq    rsi, r8
    shl     $3, r8
    addq    rdx, r8
    leaq    r8, [r8 + r12*8]

    // Load
    movsd   xmm1, [r14]
    addsd   xmm1, [r14 - 8]     // j-1
    addsd   xmm1, [r14 + 8]     // j+1
    addsd   xmm1, [r8]          // i+1
    addsd   xmm1, [r15]         // i-1

    mulsd   xmm1, xmm15

    // B_ptr[i][j]
    movq    rax, rbx
    imulq   rax, rsi
    shl     $3, rax
    addq    rcx, rax

    movsd   [rax + r12*8], xmm1

    incq    r12
    jmp     .Lloop_j_A

.Lend_j_A:
    incq    rbx
    jmp     .Lloop_i_A

.Ldark_A:
    // Same but A[i][j] <- 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    // Swapping A <-> B

    movq    rbx, 1              // Outer loop i

.Lloop_i_B:
    cmpq    rbx, rsi
    jnl     .Ldark_B

    movq    r12, 1              // Inner loop j

.Lloop_j_B:
    movq    r13, rsi
    decq    r13
    cmpq    r12, r13
    jnl     .Lend_j_B

    // B_ptr = B + i * n * 8
    movq    rax, rbx
    imulq   rax, rsi
    shl     $3, rax
    addq    rcx, rax            // rax = &B[i][0]

    leaq    r14, [rax + r12*8]

    movq    r15, rax
    subq    rsi, r15
    shl     $3, r15
    addq    rcx, r15
    leaq    r15, [r15 + r12*8]

    movq    r8, rax
    addq    rsi, r8
    shl     $3, r8
    addq    rcx, r8
    leaq    r8, [r8 + r12*8]

    movsd   xmm1, [r14]
    addsd   xmm1, [r14 - 8]
    addsd   xmm1, [r14 + 8]
    addsd   xmm1, [r8]
    addsd   xmm1, [r15]

    mulsd   xmm1, xmm15

    // A_ptr[i][j]
    movq    rax, rbx
    imulq   rax, rsi
    shl     $3, rax
    addq    rdx, rax

    movsd   [rax + r12*8], xmm1

    incq    r12
    jmp     .Lloop_j_B

.Lend_j_B:
    incq    rbx
    jmp     .Lloop_i_B

.Ldark_B:
    decq    rdi
    cmpq    rdi, 0
    jg      .Ltsteps_outer

.Lexit:
    xorpd   xmm15, xmm15
    popq    r15
    popq    r14
    popq    r13
    popq    r12
    popq    rbx
    popq    rbp
    ret

    .size jacobi2d, .-jacobi2d
