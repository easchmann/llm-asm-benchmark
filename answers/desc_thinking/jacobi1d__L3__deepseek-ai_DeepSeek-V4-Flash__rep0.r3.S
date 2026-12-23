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
    leaq -5(%r14), %rax    // n-5 (last index for vectorized 4 elements)
    cmpq %rax, %r9
    jg .Lvec_done_B

.Lvec_loop_B:
    leaq -1(%r13,%r9,8), %rax    // A[i-1]
    vmovupd (%rax), %ymm0        // A[i-1..i+2]
    vmovupd 8(%rax), %ymm1       // A[i..i+3]
    vmovupd 16(%rax), %ymm2      // A[i+1..i+4]

    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm3
    vmulpd .L_third(%rip), %ymm3, %ymm3

    leaq (%r12,%r9,8), %rax
    vmovupd %ymm3, (%rax)

    addq $4, %r9
    leaq -5(%r14), %rax
    cmpq %rax, %r9
    jle .Lvec_loop_B

.Lvec_done_B:
    // Scalar remainder for B
    cmpq %r14, %r9
    jge .Ldone_B
.Lscalar_loop_B:
    leaq -1(%r13,%r9,8), %rax
    movsd (%rax), %xmm0
    addsd 8(%rax), %xmm0
    addsd 16(%rax), %xmm0
    mulsd .L_third_s(%rip), %xmm0
    leaq (%r12,%r9,8), %rax
    movsd %xmm0, (%rax)
    incq %r9
    cmpq %r14, %r9
    jl .Lscalar_loop_B

.Ldone_B:

    // Update A from B: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i=1..n-2
    movq $1, %r9
    leaq -5(%r14), %rax
    cmpq %rax, %r9
    jg .Lvec_done_A

.Lvec_loop_A:
    leaq -1(%r12,%r9,8), %rax    // B[i-1]
    vmovupd (%rax), %ymm0        // B[i-1..i+2]
    vmovupd 8(%rax), %ymm1       // B[i..i+3]
    vmovupd 16(%rax), %ymm2      // B[i+1..i+4]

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
    cmpq %r14, %r9
    jge .Ldone_A
.Lscalar_loop_A:
    leaq -1(%r12,%r9,8), %rax
    movsd (%rax), %xmm0
    addsd 8(%rax), %xmm0
    addsd 16(%rax), %xmm0
    mulsd .L_third_s(%rip), %xmm0
    leaq (%r13,%r9,8), %rax
    movsd %xmm0, (%rax)
    incq %r9
    cmpq %r14, %r9
    jl .Lscalar_loop_A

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

.Lfunc_end:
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

    .size jacobi1d, .Lfunc_end - jacobi1d
