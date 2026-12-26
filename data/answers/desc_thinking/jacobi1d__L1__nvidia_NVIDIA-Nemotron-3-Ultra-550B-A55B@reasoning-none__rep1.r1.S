.file   "jacobi1d.S"
.text
.globl  jacobi1d
.type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# RDI = tsteps
# RSI = n
# RDX = A
# RCX = B

jacobi1d:
    # Check if tsteps == 0
    testq   %rdi, %rdi
    jz      .Lreturn

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    # Constant 1/3 in ymm4 (all 4 lanes)
    movabsq $0x3fd5555555555555, %rax   # 1.0/3.0 as double bit pattern
    movq    %rax, %xmm4       # Move to xmm register (fixes vmovsd error)
    vbroadcastsd %xmm4, %ymm4 # Broadcast to ymm4

.Ltsteps_loop:
    # --- First loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2 ---
    # Vectorized with AVX2 (4 doubles per iteration)
    # i in rcx. Start at 1.
    movq    $1, %rcx
    # Vector loop limit: i <= n-5 (so i+3 <= n-2)
    leaq    -5(%r14), %rax    # n-5
    cmpq    %rax, %rcx
    jg      .Lscalar1         # Skip vector loop if n < 6

.Lvec1:
    # Load A[i-1 .. i+2] -> ymm0
    vmovupd -8(%r12, %rcx, 8), %ymm0
    # Load A[i .. i+3]   -> ymm1
    vmovupd (%r12, %rcx, 8), %ymm1
    # Load A[i+1 .. i+4] -> ymm2
    vmovupd 8(%r12, %rcx, 8), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0

    vmovupd %ymm0, (%r13, %rcx, 8)  # Store B[i..i+3]

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jle     .Lvec1

.Lscalar1:
    # Scalar remainder: i from current rcx to n-2
    leaq    -2(%r14), %rax   # n-2
    cmpq    %rax, %rcx
    jg      .Lloop1_done
.Lscalar1_loop:
    vmovsd  -8(%r12, %rcx, 8), %xmm0
    vaddsd  (%r12, %rcx, 8), %xmm0, %xmm0
    vaddsd  8(%r12, %rcx, 8), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rcx, 8)
    incq    %rcx
    cmpq    %rax, %rcx
    jle     .Lscalar1_loop

.Lloop1_done:
    # --- Second loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2 ---
    movq    $1, %rcx
    leaq    -5(%r14), %rax    # n-5
    cmpq    %rax, %rcx
    jg      .Lscalar2

.Lvec2:
    vmovupd -8(%r13, %rcx, 8), %ymm0
    vmovupd (%r13, %rcx, 8), %ymm1
    vmovupd 8(%r13, %rcx, 8), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0

    vmovupd %ymm0, (%r12, %rcx, 8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jle     .Lvec2

.Lscalar2:
    leaq    -2(%r14), %rax   # n-2
    cmpq    %rax, %rcx
    jg      .Lloop2_done
.Lscalar2_loop:
    vmovsd  -8(%r13, %rcx, 8), %xmm0
    vaddsd  (%r13, %rcx, 8), %xmm0, %xmm0
    vaddsd  8(%r13, %rcx, 8), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %rcx, 8)
    incq    %rcx
    cmpq    %rax, %rcx
    jle     .Lscalar2_loop

.Lloop2_done:
    decq    %r15
    jnz     .Ltsteps_loop

    # Restore and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lreturn:
    ret

.size jacobi1d, .-jacobi1d
