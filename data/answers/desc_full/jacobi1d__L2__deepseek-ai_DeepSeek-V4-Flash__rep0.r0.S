    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Compute interior size: n-2
    subq    $2, %r13

    # If interior size <= 0, return (n>=3 so this is safe but check anyway)
    cmpq    $0, %r13
    jle     .Ldone

    # Compute vectorized iteration count: floor((n-2) / 4) * 4
    movq    %r13, %rax
    andq    $-4, %rax           # round down to multiple of 4
    movq    %rax, %r8           # r8 = vector count

    # Scalar remainder: n-2 - vector_count
    movq    %r13, %r9
    subq    %r8, %r9            # r9 = remainder (0..3)

    # Loop over steps
    movq    %r12, %r10          # step counter
.Lstep_loop:
    # Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i=1..n-2
    # We will process vector chunks (4 doubles) and scalar tail.

    xorq    %r11, %r11          # i = 0 (relative to interior start, i=1)
    cmpq    $0, %r8
    je      .Lscalar_rem1

    # Vector loop for first step
.Lvec_loop1:
    # Load A[i-1..i+2] (4 values for B[i..i+3])
    vmovupd (%r14, %r11, 8), %ymm0     # A[i-1..i+2] (4 doubles)
    vmovupd 8(%r14, %r11, 8), %ymm1    # A[i..i+3] (4 doubles)
    vmovupd 16(%r14, %r11, 8), %ymm2   # A[i+1..i+4] (4 doubles)

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3

    vmovupd %ymm3, (%r15, %r11, 8)     # B[i..i+3]

    addq    $4, %r11
    cmpq    %r8, %r11
    jl      .Lvec_loop1

.Lscalar_rem1:
    # Scalar remainder for step 1
    cmpq    $0, %r9
    je      .Lstep2_start
    movq    %r8, %r11           # start index for scalar tail
.Lscalar1:
    movq    %r11, %rax
    incq    %rax                # i+1
    vmovsd  (%r14, %rax, 8), %xmm0    # A[i+1]
    movq    %r11, %rax
    vmovsd  (%r14, %rax, 8), %xmm1    # A[i]
    vaddsd  %xmm0, %xmm1, %xmm0
    movq    %r11, %rax
    decq    %rax
    vmovsd  (%r14, %rax, 8), %xmm1    # A[i-1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15, %r11, 8)    # B[i]

    incq    %r11
    cmpq    %r13, %r11
    jl      .Lscalar1

.Lstep2_start:
    # Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i=1..n-2
    xorq    %r11, %r11          # i = 0
    cmpq    $0, %r8
    je      .Lscalar_rem2

    # Vector loop for second step
.Lvec_loop2:
    vmovupd (%r15, %r11, 8), %ymm0     # B[i-1..i+2]
    vmovupd 8(%r15, %r11, 8), %ymm1    # B[i..i+3]
    vmovupd 16(%r15, %r11, 8), %ymm2   # B[i+1..i+4]

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3

    vmovupd %ymm3, (%r14, %r11, 8)     # A[i..i+3]

    addq    $4, %r11
    cmpq    %r8, %r11
    jl      .Lvec_loop2

.Lscalar_rem2:
    # Scalar remainder for step 2
    cmpq    $0, %r9
    je      .Lstep_done
    movq    %r8, %r11           # start index for scalar tail
.Lscalar2:
    movq    %r11, %rax
    incq    %rax
    vmovsd  (%r15, %rax, 8), %xmm0    # B[i+1]
    movq    %r11, %rax
    vmovsd  (%r15, %rax, 8), %xmm1    # B[i]
    vaddsd  %xmm0, %xmm1, %xmm0
    movq    %r11, %rax
    decq    %rax
    vmovsd  (%r15, %rax, 8), %xmm1    # B[i-1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %r11, 8)    # A[i]

    incq    %r11
    cmpq    %r13, %r11
    jl      .Lscalar2

.Lstep_done:
    decq    %r10
    jnz     .Lstep_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lone_third:
    .double 0.333333333333333333333333333333333
.Lthree:
    .double 3.0
