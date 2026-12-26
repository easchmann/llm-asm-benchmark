    .text
    .globl jacobi1d
    .type jacobi1d, @function

// void jacobi1d(long tsteps, long n, double *A, double *B)
// rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15        // r15 = tsteps
    movq %rsi, %r14        // r14 = n
    movq %rdx, %r13        // r13 = A
    movq %rcx, %r12        // r12 = B

    xorq %r10, %r10        // r10 = tstep counter
    testq %r15, %r15
    jz .Ldone

.Ltstep_loop:
    // Update B from A: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, for i = 1..n-2
    movq $1, %r9           // i = 1
    
    // Vectorized processing: process 4 elements at a time
    // Last valid i for 4-element vector: n-5 (since we need i+3 <= n-2)
    leaq -5(%r14), %rax    // n-5
    cmpq %rax, %r9
    jg .Lvec_done_B

.Lvec_loop_B:
    // Compute A[i-1], A[i], A[i+1] for 4 consecutive i values
    leaq -1(%r13,%r9,8), %rax    // ptr to A[i-1]
    vmovupd (%rax), %ymm0        // A[i-1], A[i], A[i+1], A[i+2]
    vmovupd 8(%rax), %ymm1       // A[i], A[i+1], A[i+2], A[i+3]
    vmovupd 16(%rax), %ymm2      // A[i+1], A[i+2], A[i+3], A[i+4]

    vaddpd %ymm0, %ymm1, %ymm3   // A[i-1]+A[i], ...
    vaddpd %ymm3, %ymm2, %ymm3   // sum of 3
    vmulpd .L_third(%rip), %ymm3, %ymm3

    leaq (%r12,%r9,8), %rax
    vmovupd %ymm3, (%rax)

    addq $4, %r9
    leaq -5(%r14), %rax
    cmpq %rax, %r9
    jle .Lvec_loop_B

.Lvec_done_B:
    // Scalar remainder for B: i from r9 to n-2
    leaq -2(%r14), %rax    // n-2
    cmpq %rax, %r9
    jg .Ldone_B
.Lscalar_loop_B:
    leaq -1(%r13,%r9,8), %rax
    movsd (%rax), %xmm0
    addsd 8(%rax), %xmm0
    addsd 16(%rax), %xmm0
    mulsd .L_third_s(%rip), %xmm0
    leaq (%r12,%r9,8), %rax
    movsd %xmm0, (%rax)
    incq %r9
    leaq -2(%r14), %rax
    cmpq %rax, %r9
    jle .Lscalar_loop_B

.Ldone_B:

    // Update A from B: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i=1..n-2
    movq $1, %r9
    
    // Vectorized processing
    leaq -5(%r14), %rax    // n-5
    cmpq %rax, %r9
    jg .Lvec_done_A

.Lvec_loop_A:
    leaq -1(%r12,%r9,8), %rax    // ptr to B[i-1]
    vmovupd (%rax), %ymm0        // B[i-1], B[i], B[i+1], B[i+2]
    vmovupd 8(%rax), %ymm1       // B[i], B[i+1], B[i+2], B[i+3]
    vmovupd 16(%rax), %ymm2      // B[i+1], B[i+2], B[i+3], B[i+4]

    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm3
    vmulpd .L_third(%rip), %ymm3, %ymm3

    leaq (%r13,%r9,8), %rax
    vmovupd %ymm3, (%rax)

    addq $4, %r9
    leaq -5(%r14), %rax
    cmpq %rax, %r9
    jle .Lvec_loop_A

.Lvec_done_A:
    // Scalar remainder for A
    leaq -2(%r14), %rax    // n-2
    cmpq %rax, %r9
    jg .Ldone_A
.Lscalar_loop_A:
    leaq -1(%r12,%r9,8), %rax
    movsd (%rax), %xmm0
    addsd 8(%rax), %xmm0
    addsd 16(%rax), %xmm0
    mulsd .L_third_s(%rip), %xmm0
    leaq (%r13,%r9,8), %rax
    movsd %xmm0, (%rax)
    incq %r9
    leaq -2(%r14), %rax
    cmpq %rax, %r9
    jle .Lscalar_loop_A

.Ldone_A:
    incq %r10
    cmpq %r15, %r10
    jl .Ltstep_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 32
.L_third:
    .double 0.3333333333333333
    .double 0.3333333333333333
    .double 0.3333333333333333
    .double 0.3333333333333333
    .align 8
.L_third_s:
    .double 0.3333333333333333

    .size jacobi1d, .-jacobi1d
