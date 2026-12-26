/* 1D Jacobi solver with AVX2 vectorization
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 */
.section .text
.globl jacobi1d
.type jacobi1d, @function
.align 16
jacobi1d:
    /* Prologue: save callee-saved registers */
    pushq   %r12
    pushq   %r13
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -16
    .cfi_offset %r13, -24

    /* Arguments:
     *   %rdi = tsteps
     *   %rsi = n
     *   %rdx = A
     *   %rcx = B
     */
    movq    %rdx, %r12            // A_base
    movq    %rcx, %r13            // B_base
    movq    %rsi, %r10            // n
    subq    $2, %r10              // n_minus_2 = n - 2
    movq    %r10, %r8
    subq    $3, %r8               // vec_limit = n - 5 (max i for 4-wide vector loop)

    /* Load constant 1/3 */
    vbroadcastsd .LC1_3(%rip), %ymm15   // vector 1/3
    vmovsd       .LC1_3(%rip), %xmm14   // scalar 1/3

    /* Outer loop over tsteps */
    testq   %rdi, %rdi
    jle     .Lend_tsteps

.Louter_loop:
    /* ===== Update B from A ===== */
    movq    $1, %r9                   // i = 1

    /* Vectorized part: process 4 elements per iteration */
    cmpq    %r8, %r9
    jg      .Lscalar_B

.Lvec_B:
    vmovupd -8(%r12,%r9,8), %ymm0     // A[i-1 .. i+2]
    vmovupd (%r12,%r9,8), %ymm1       // A[i   .. i+3]
    vmovupd 8(%r12,%r9,8), %ymm2      // A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0      // multiply by 1/3
    vmovupd %ymm0, (%r13,%r9,8)       // store to B[i .. i+3]
    addq    $4, %r9
    cmpq    %r8, %r9
    jle     .Lvec_B

    /* Scalar cleanup for remaining elements (1 to 3) */
.Lscalar_B:
    cmpq    %r10, %r9
    jg      .Ldone_B

.Lscalar_loop_B:
    vmovsd  -8(%r12,%r9,8), %xmm0     // A[i-1]
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0 // + A[i]
    vaddsd  8(%r12,%r9,8), %xmm0, %xmm0 // + A[i+1]
    vmulsd  %xmm14, %xmm0, %xmm0      // * 1/3
    vmovsd  %xmm0, (%r13,%r9,8)       // B[i]
    incq    %r9
    cmpq    %r10, %r9
    jle     .Lscalar_loop_B

.Ldone_B:
    /* ===== Update A from B ===== */
    movq    $1, %r9                   // i = 1

    cmpq    %r8, %r9
    jg      .Lscalar_A

.Lvec_A:
    vmovupd -8(%r13,%r9,8), %ymm0     // B[i-1 .. i+2]
    vmovupd (%r13,%r9,8), %ymm1       // B[i   .. i+3]
    vmovupd 8(%r13,%r9,8), %ymm2      // B[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r9,8)       // store to A[i .. i+3]
    addq    $4, %r9
    cmpq    %r8, %r9
    jle     .Lvec_A

.Lscalar_A:
    cmpq    %r10, %r9
    jg      .Ldone_A

.Lscalar_loop_A:
    vmovsd  -8(%r13,%r9,8), %xmm0
    vaddsd  (%r13,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r13,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r9,8)
    incq    %r9
    cmpq    %r10, %r9
    jle     .Lscalar_loop_A

.Ldone_A:
    decq    %rdi
    jne     .Louter_loop

.Lend_tsteps:
    /* Epilogue */
    popq    %r13
    popq    %r12
    ret

.section .rodata
.align 8
.LC1_3:
    .quad 0x3FD5555555555555   // double 1.0/3.0

.size jacobi1d, .-jacobi1d
