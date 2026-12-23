    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # n-2 = number of interior points
    leaq    -2(%rsi), %r8         # r8 = n-2 (interior elements count)
    
    # Check if we have at least 8 interior elements for AVX2 path
    cmpq    $8, %r8
    jl      .Lscalar_path         # If less than 8, use scalar
    
    # Vectorized path using AVX2 (process 4 doubles at a time)
    movq    %r8, %r9              # r9 = interior count
    andq    $-4, %r9              # r9 = interior count rounded down to multiple of 4
    
    # Main loop over time steps
    xorl    %r10d, %r10d          # tstep counter
.Ltime_loop:
    # Compute B from A: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # Process left-aligned blocks
    xorl    %r11d, %r11d          # vector index counter (in doubles)
    leaq    1(%rdx), %r12         # r12 = A+1 (start of interior reads for A)
    movq    %rcx, %r13            # r13 = B
    
.Lcompute_B_loop:
    # Load A[i-1], A[i], A[i+1] (with padding for last block)
    vmovupd (%r12,%r11,8), %ymm0  # A[i-1..i+2] (4 elements)
    vmovupd 8(%r12,%r11,8), %ymm1 # A[i..i+3] (4 elements)
    vmovupd 16(%r12,%r11,8), %ymm2 # A[i+1..i+4] (4 elements)
    
    vaddpd  %ymm0, %ymm1, %ymm3   # A[i-1] + A[i]
    vaddpd  %ymm3, %ymm2, %ymm3   # + A[i+1]
    
    # Divide by 3
    vmulpd  .L_third(%rip), %ymm3, %ymm3
    
    # Store to B
    vmovupd %ymm3, (%r13,%r11,8)
    
    addq    $4, %r11              # advance by 4 doubles
    cmpq    %r9, %r11
    jl      .Lcompute_B_loop
    
    # Handle remainder (less than 4 elements)
    cmpq    %r9, %r8
    je      .Lafter_B
    movq    %r9, %r11             # start from where we left off
.LB_remainder:
    movsd   (%r12,%r11,8), %xmm0  # A[i-1]
    movsd   8(%r12,%r11,8), %xmm1 # A[i]
    movsd   16(%r12,%r11,8), %xmm2# A[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .L_third_scalar(%rip), %xmm0
    movsd   %xmm0, (%r13,%r11,8)  # Store to B[i]
    incq    %r11
    cmpq    %r8, %r11
    jl      .LB_remainder
    
.Lafter_B:
    # Compute A from B: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    xorl    %r11d, %r11d          # reset index
    leaq    1(%rcx), %r12         # r12 = B+1
    movq    %rdx, %r13            # r13 = A
    
.Lcompute_A_loop:
    vmovupd (%r12,%r11,8), %ymm0  # B[i-1..i+2]
    vmovupd 8(%r12,%r11,8), %ymm1 # B[i..i+3]
    vmovupd 16(%r12,%r11,8), %ymm2 # B[i+1..i+4]
    
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmulpd  .L_third(%rip), %ymm3, %ymm3
    
    vmovupd %ymm3, (%r13,%r11,8)
    
    addq    $4, %r11
    cmpq    %r9, %r11
    jl      .Lcompute_A_loop
    
    cmpq    %r9, %r8
    je      .Lafter_A
    movq    %r9, %r11
.LA_remainder:
    movsd   (%r12,%r11,8), %xmm0
    movsd   8(%r12,%r11,8), %xmm1
    movsd   16(%r12,%r11,8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .L_third_scalar(%rip), %xmm0
    movsd   %xmm0, (%r13,%r11,8)
    incq    %r11
    cmpq    %r8, %r11
    jl      .LA_remainder
    
.Lafter_A:
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Ltime_loop
    jmp     .Ldone
    
.Lscalar_path:
    # Scalar path for n-2 < 8
    xorl    %r10d, %r10d          # tstep counter
.Lscalar_time_loop:
    xorl    %r11d, %r11d          # index i = 1..n-2
    leaq    1(%rdx), %r12         # A+1
    movq    %rcx, %r13            # B
    
.Lscalar_B_loop:
    movsd   -8(%r12,%r11,8), %xmm0  # A[i-1]
    movsd   (%r12,%r11,8), %xmm1    # A[i]
    movsd   8(%r12,%r11,8), %xmm2   # A[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .L_third_scalar(%rip), %xmm0
    movsd   %xmm0, (%r13,%r11,8)    # B[i]
    incq    %r11
    cmpq    %r8, %r11
    jl      .Lscalar_B_loop
    
    leaq    1(%rcx), %r12           # B+1
    movq    %rdx, %r13              # A
    xorl    %r11d, %r11d
    
.Lscalar_A_loop:
    movsd   -8(%r12,%r11,8), %xmm0  # B[i-1]
    movsd   (%r12,%r11,8), %xmm1    # B[i]
    movsd   8(%r12,%r11,8), %xmm2   # B[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .L_third_scalar(%rip), %xmm0
    movsd   %xmm0, (%r13,%r11,8)    # A[i]
    incq    %r11
    cmpq    %r8, %r11
    jl      .Lscalar_A_loop
    
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lscalar_time_loop
    
.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 32
.L_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333

.L_third_scalar:
    .double 0.33333333333333333333

    .size jacobi1d, .-jacobi1d
