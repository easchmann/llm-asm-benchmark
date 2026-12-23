    .text
    .globl jacobi2d
    .type jacobi2d, @function

// void jacobi2d(long tsteps, long n, double *A, double *B)
// rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          // align stack to 16 bytes

    // Save arguments
    movq    %rdi, %r12        // tsteps
    movq    %rsi, %r13        // n
    movq    %rdx, %r14        // A
    movq    %rcx, %r15        // B

    // Precompute row stride in bytes
    movq    %r13, %rax
    shlq    $3, %rax          // n*8
    movq    %rax, %rbx        // row_stride_bytes

    // Load constant 0.2
    movsd   .Ldouble_02(%rip), %xmm15

    // Loop over timesteps
    xorq    %r11, %r11        // tstep counter
.Ltstep_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    // Update B from A
    movq    $1, %rdx          // i = 1
.Li_loop_B:
    movq    %r13, %rax
    subq    $2, %rax          // n-2
    cmpq    %rax, %rdx
    jg      .L_B_done

    // Compute base pointer for row i, column 1
    movq    %rdx, %rax
    imulq   %r13, %rax        // i*n
    addq    $1, %rax          // i*n+1
    leaq    (%r14,%rax,8), %r8  // A + (i*n+1)*8
    leaq    (%r15,%rax,8), %r9  // B + (i*n+1)*8

    // Inner loop over columns j = 1 to n-2
    movq    $1, %rcx          // j
.Lj_loop_B:
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %rcx
    jg      .Lj_done_B

    // Load A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
    movsd   (%r8), %xmm0      // A[i][j]
    movsd   -8(%r8), %xmm1    // A[i][j-1]
    movsd   8(%r8), %xmm2     // A[i][j+1]
    movsd   (%r8,%rbx), %xmm3 // A[i+1][j]
    movq    %rbx, %rax
    negq    %rax
    movsd   (%r8,%rax), %xmm4 // A[i-1][j]

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    // Multiply by 0.2
    mulsd   %xmm15, %xmm0

    // Store to B[i][j]
    movsd   %xmm0, (%r9)

    // Advance pointers
    addq    $8, %r8
    addq    $8, %r9
    incq    %rcx
    jmp     .Lj_loop_B

.Lj_done_B:
    incq    %rdx
    jmp     .Li_loop_B

.L_B_done:
    // Update A from B
    movq    $1, %rdx          // i = 1
.Li_loop_A:
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %rdx
    jg      .L_A_done

    // Compute base pointer for row i, column 1
    movq    %rdx, %rax
    imulq   %r13, %rax        // i*n
    addq    $1, %rax          // i*n+1
    leaq    (%r14,%rax,8), %r8  // A + (i*n+1)*8
    leaq    (%r15,%rax,8), %r9  // B + (i*n+1)*8

    // Inner loop over columns j = 1 to n-2
    movq    $1, %rcx          // j
.Lj_loop_A:
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %rcx
    jg      .Lj_done_A

    // Load B[i][j], B[i][j-1], B[i][j+1], B[i+1][j], B[i-1][j]
    movsd   (%r9), %xmm0      // B[i][j]
    movsd   -8(%r9), %xmm1    // B[i][j-1]
    movsd   8(%r9), %xmm2     // B[i][j+1]
    movsd   (%r9,%rbx), %xmm3 // B[i+1][j]
    movq    %rbx, %rax
    negq    %rax
    movsd   (%r9,%rax), %xmm4 // B[i-1][j]

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    // Multiply by 0.2
    mulsd   %xmm15, %xmm0

    // Store to A[i][j]
    movsd   %xmm0, (%r8)

    // Advance pointers
    addq    $8, %r8
    addq    $8, %r9
    incq    %rcx
    jmp     .Lj_loop_A

.Lj_done_A:
    incq    %rdx
    jmp     .Li_loop_A

.L_A_done:
    incq    %r11
    jmp     .Ltstep_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Ldouble_02:
    .double 0.2
