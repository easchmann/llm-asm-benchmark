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

    // tsteps in rdi, n in rsi, A in rdx, B in rcx
    movq %rdi, %r15        // r15 = tsteps
    movq %rsi, %r14        // r14 = n
    movq %rdx, %r13        // r13 = A
    movq %rcx, %r12        // r12 = B

    // Determine vectorizable count: interior elements 1 .. n-2
    // For vector processing we can process 4 doubles at a time.
    movq %r14, %rax
    subq $2, %rax           // interior count = n-2
    movq %rax, %r11         // r11 = interior count

    // We'll process interior in chunks of 4, handling remainder scalar.
    xorq %r10, %r10         // r10 = loop index for tsteps (0..tsteps-1)
    testq %r15, %r15
    jz .Ldone

.Ltstep_loop:
    // Update B from A: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, for i = 1..n-2
    // We'll load A[0..n-1], compute for i=1..n-2.
    // Simpler: scalar loop, but we can do vector with 4 doubles.
    movq $1, %r9            // r9 = i (start at 1)
    // First, handle vectorizable part: for i=1; i+3 <= n-2; i+=4
    leaq -5(%r14), %rax     // n-5 = last i for vector (i+3 <= n-2 => i <= n-5)
    cmpq %rax, %r9
    jg .Lvec_done_B

.Lvec_loop_B:
    // Load A[i-1], A[i], A[i+1], A[i+2] for three-neighborhood computation
    // We'll use unaligned loads.
    movq %r9, %rbx
    leaq -1(%r13,%rbx,8), %rax    // address of A[i-1]
    vmovupd (%rax), %ymm0          // A[i-1..i+2]
    vmovupd 8(%rax), %ymm1         // A[i..i+3]
    vmovupd 16(%rax), %ymm2        // A[i+1..i+4]

    vaddpd %ymm0, %ymm1, %ymm3    // A[i-1] + A[i]
    vaddpd %ymm3, %ymm2, %ymm3    // + A[i+1]

    vmulpd .L_third(%rip), %ymm3, %ymm3  // /3

    // Store to B[i..i+3]
    leaq (%r12,%rbx,8), %rax
    vmovupd %ymm3, (%rax)

    addq $4, %r9
    leaq -5(%r14), %rax
    cmpq %rax, %r9
    jle .Lvec_loop_B

.Lvec_done_B:
    // Scalar remainder for B
.Lscalar_loop_B:
    cmpq %r14, %r9          // while i < n-1  (since i <= n-2)
    jge .Ldone_B
    // compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq %r9, %rbx
    leaq -1(%r13,%rbx,8), %rax
    movsd (%rax), %xmm0
    addsd 8(%rax), %xmm0
    addsd 16(%rax), %xmm0
    mulsd .L_third_s(%rip), %xmm0
    leaq (%r12,%rbx,8), %rax
    movsd %xmm0, (%rax)
    incq %r9
    jmp .Lscalar_loop_B

.Ldone_B:

    // Now update A from B: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i=1..n-2
    movq $1, %r9
    leaq -5(%r14), %rax
    cmpq %rax, %r9
    jg .Lvec_done_A

.Lvec_loop_A:
    // Similar to above but using B as source
    movq %r9, %rbx
    leaq -1(%r12,%rbx,8), %rax
    vmovupd (%rax), %ymm0          // B[i-1..i+2]
    vmovupd 8(%rax), %ymm1         // B[i..i+3]
    vmovupd 16(%rax), %ymm2        // B[i+1..i+4]

    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm3
    vmulpd .L_third(%rip), %ymm3, %ymm3

    leaq (%r13,%rbx,8), %rax
    vmovupd %ymm3, (%rax)

    addq $4, %r9
    leaq -5(%r14), %rax
    cmpq %rax, %r9
    jle .Lvec_loop_A

.Lvec_done_A:
.Lscalar_loop_A:
    cmpq %r14, %r9
    jge .Ldone_A
    movq %r9, %rbx
    leaq -1(%r12,%rbx,8), %rax
    movsd (%rax), %xmm0
    addsd 8(%rax), %xmm0
    addsd 16(%rax), %xmm0
    mulsd .L_third_s(%rip), %xmm0
    leaq (%r13,%rbx,8), %rax
    movsd %xmm0, (%rax)
    incq %r9
    jmp .Lscalar_loop_A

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
