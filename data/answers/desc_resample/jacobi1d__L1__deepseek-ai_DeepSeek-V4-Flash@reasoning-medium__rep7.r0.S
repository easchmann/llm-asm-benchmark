# x86-64 AT&T syntax, System V calling convention
# void jacobi1d(long tsteps, long n, double *A, double *B)

    .section .rodata
    .align 8
.LC0:
    .double 0.3333333333333333   # 1/3

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r12        # tsteps
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B

    # Load 1/3 constants
    movsd   .LC0(%rip), %xmm3  # scalar 1/3
    vbroadcastsd .LC0(%rip), %ymm4  # vector 1/3

    # If tsteps <= 0, exit (spec says >= 1, but keep for safety)
    testq   %r12, %r12
    jle     .Lend

.Louter_loop:
    # ==================== B update ====================
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3  for i = 1 .. n-2

    movl    $1, %r9d           # i = 1
    movq    %r13, %r10
    subq    $5, %r10           # n-5  (last i for vector loop)
    cmpq    %r9, %r10
    jl      .Lb_scalar_entry   # if n-5 < 1, skip vector loop

.Lb_vec_loop:
    # Process i, i+1, i+2, i+3
    # Pointers into A
    movq    %r14, %rsi
    leaq    -8(%rsi,%r9,8), %rdx   # A + (i-1)
    leaq    (%rsi,%r9,8), %r8      # A + i
    leaq    8(%rsi,%r9,8), %rcx    # A + (i+1)

    vmovupd (%rdx), %ymm1       # A[i-1 .. i+2]
    vmovupd (%r8),  %ymm2       # A[i   .. i+3]
    vmovupd (%rcx), %ymm3       # A[i+1 .. i+4]

    vaddpd  %ymm2, %ymm1, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0

    # Store to B + i
    leaq    (%r15,%r9,8), %rdx
    vmovupd %ymm0, (%rdx)

    addq    $4, %r9
    cmpq    %r9, %r10          # while i <= n-5
    jle     .Lb_vec_loop

.Lb_scalar_entry:
    movq    %r13, %r10
    subq    $2, %r10           # n-2, last i to update
.Lb_scalar_loop:
    cmpq    %r10, %r9
    jg      .Lb_scalar_done

    # scalar: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    vmovsd  -8(%r14,%r9,8), %xmm0
    vmovsd  (%r14,%r9,8), %xmm1
    vmovsd  8(%r14,%r9,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r9,8)

    incq    %r9
    jmp     .Lb_scalar_loop
.Lb_scalar_done:

    # ==================== A update ====================
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for i = 1 .. n-2

    movl    $1, %r9d           # i = 1
    movq    %r13, %r10
    subq    $5, %r10           # n-5
    cmpq    %r9, %r10
    jl      .La_scalar_entry

.La_vec_loop:
    # Pointers into B
    movq    %r15, %rsi
    leaq    -8(%rsi,%r9,8), %rdx   # B + (i-1)
    leaq    (%rsi,%r9,8), %r8      # B + i
    leaq    8(%rsi,%r9,8), %rcx    # B + (i+1)

    vmovupd (%rdx), %ymm1       # B[i-1 .. i+2]
    vmovupd (%r8),  %ymm2       # B[i   .. i+3]
    vmovupd (%rcx), %ymm3       # B[i+1 .. i+4]

    vaddpd  %ymm2, %ymm1, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0

    # Store to A + i
    leaq    (%r14,%r9,8), %rdx
    vmovupd %ymm0, (%rdx)

    addq    $4, %r9
    cmpq    %r9, %r10          # while i <= n-5
    jle     .La_vec_loop

.La_scalar_entry:
    movq    %r13, %r10
    subq    $2, %r10           # n-2
.La_scalar_loop:
    cmpq    %r10, %r9
    jg      .La_scalar_done

    # scalar: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    vmovsd  -8(%r15,%r9,8), %xmm0
    vmovsd  (%r15,%r9,8), %xmm1
    vmovsd  8(%r15,%r9,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r9,8)

    incq    %r9
    jmp     .La_scalar_loop
.La_scalar_done:

    # Decrement tsteps and loop
    decq    %r12
    jnz     .Louter_loop

.Lend:
    vzeroupper                  # clear upper parts of YMM to avoid SSE/AVX transition penalty
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size   jacobi1d, .-jacobi1d
