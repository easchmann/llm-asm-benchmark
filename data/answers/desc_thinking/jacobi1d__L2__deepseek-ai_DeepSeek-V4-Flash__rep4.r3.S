    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# n >= 3, tsteps >= 1

jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r8 = n-2 (number of interior elements)
    leaq    -2(%rsi), %r8

    # Check for small n (less than 4 interior elements) -> scalar path
    cmpq    $4, %r8
    jl      .Lscalar_path

    # Vectorized AVX2 path: process 4 doubles per iteration
    movq    %r8, %r9
    andq    $-4, %r9          # r9 = interior count rounded down to multiple of 4

    # Main time loop
    xorl    %r10d, %r10d      # tstep counter
.Ltime_loop:
    # ---- Compute B from A: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----
    xorl    %r11d, %r11d      # vector index (in doubles)
    leaq    1(%rdx), %r12     # r12 = A+1 (points to A[1])
    movq    %rcx, %r13        # r13 = B (store pointer)

.Lcompute_B_loop:
    # Load A[i-1], A[i], A[i+1] for 4 consecutive i's
    vmovupd -8(%r12,%r11,8), %ymm0   # A[i-1] .. A[i+2]  (but we use -8 offset)
    # Actually, better: use r12 = A, and compute with offset
    # Let's redo: use direct indexing from A and B
    # We'll use separate registers for clarity
    movq    %rdx, %rax        # rax = A base
    leaq    (%rax,%r11,8), %rax   # rax = A + i*8 (i is the first interior index)
    vmovupd -8(%rax), %ymm0   # A[i-1] .. A[i+2]
    vmovupd (%rax), %ymm1     # A[i] .. A[i+3]
    vmovupd 8(%rax), %ymm2    # A[i+1] .. A[i+4]

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmulpd  .L_third(%rip), %ymm3, %ymm3

    # Store to B[i] .. B[i+3]
    movq    %rcx, %rbx        # rbx = B base
    leaq    (%rbx,%r11,8), %rbx
    vmovupd %ymm3, (%rbx)

    addq    $4, %r11
    cmpq    %r9, %r11
    jl      .Lcompute_B_loop

    # Handle remainder (if n-2 not multiple of 4)
    cmpq    %r9, %r8
    je      .Lafter_B
    movq    %r9, %r11
.LB_remainder:
    movq    %rdx, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   -8(%rax), %xmm0   # A[i-1]
    movsd   (%rax), %xmm1     # A[i]
    movsd   8(%rax), %xmm2    # A[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .L_third_scalar(%rip), %xmm0
    movq    %rcx, %rbx
    leaq    (%rbx,%r11,8), %rbx
    movsd   %xmm0, (%rbx)     # B[i]
    incq    %r11
    cmpq    %r8, %r11
    jl      .LB_remainder

.Lafter_B:
    # ---- Compute A from B: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----
    xorl    %r11d, %r11d
.Lcompute_A_loop:
    movq    %rcx, %rax        # B base
    leaq    (%rax,%r11,8), %rax
    vmovupd -8(%rax), %ymm0   # B[i-1] .. B[i+2]
    vmovupd (%rax), %ymm1     # B[i] .. B[i+3]
    vmovupd 8(%rax), %ymm2    # B[i+1] .. B[i+4]

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmulpd  .L_third(%rip), %ymm3, %ymm3

    movq    %rdx, %rbx        # A base
    leaq    (%rbx,%r11,8), %rbx
    vmovupd %ymm3, (%rbx)

    addq    $4, %r11
    cmpq    %r9, %r11
    jl      .Lcompute_A_loop

    cmpq    %r9, %r8
    je      .Lafter_A
    movq    %r9, %r11
.LA_remainder:
    movq    %rcx, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   -8(%rax), %xmm0   # B[i-1]
    movsd   (%rax), %xmm1     # B[i]
    movsd   8(%rax), %xmm2    # B[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .L_third_scalar(%rip), %xmm0
    movq    %rdx, %rbx
    leaq    (%rbx,%r11,8), %rbx
    movsd   %xmm0, (%rbx)     # A[i]
    incq    %r11
    cmpq    %r8, %r11
    jl      .LA_remainder

.Lafter_A:
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Ltime_loop
    jmp     .Ldone

.Lscalar_path:
    # Scalar path for small n
    xorl    %r10d, %r10d
.Lscalar_time_loop:
    # Compute B from A
    xorl    %r11d, %r11d      # i = 1..n-2
.Lscalar_B_loop:
    movq    %rdx, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   -8(%rax), %xmm0   # A[i-1]
    movsd   (%rax), %xmm1     # A[i]
    movsd   8(%rax), %xmm2    # A[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .L_third_scalar(%rip), %xmm0
    movq    %rcx, %rbx
    leaq    (%rbx,%r11,8), %rbx
    movsd   %xmm0, (%rbx)     # B[i]
    incq    %r11
    cmpq    %r8, %r11
    jl      .Lscalar_B_loop

    # Compute A from B
    xorl    %r11d, %r11d
.Lscalar_A_loop:
    movq    %rcx, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   -8(%rax), %xmm0   # B[i-1]
    movsd   (%rax), %xmm1     # B[i]
    movsd   8(%rax), %xmm2    # B[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .L_third_scalar(%rip), %xmm0
    movq    %rdx, %rbx
    leaq    (%rbx,%r11,8), %rbx
    movsd   %xmm0, (%rbx)     # A[i]
    incq    %r11
    cmpq    %r8, %r11
    jl      .Lscalar_A_loop

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lscalar_time_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
.L_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333

.L_third_scalar:
    .double 0.33333333333333333333
