.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx        # tsteps
    movq    %rsi, %r12        # n
    movq    %rdx, %r13        # A
    movq    %rcx, %r14        # B

    # Compute vec_iters = (n-2) / 4, rem = (n-2) % 4
    movq    %r12, %rax
    subq    $2, %rax          # n-2
    movq    $4, %rcx
    xorq    %rdx, %rdx
    divq    %rcx              # rax = (n-2)/4, rdx = (n-2)%4
    movq    %rax, %r15        # vec_iters (preserved across outer loop)
    movq    %rdx, %rbp        # rem (preserved across outer loop)

    # Load constant 1/3 = 0x3fd5555555555555 into %ymm15 (broadcast to 4 doubles)
    movq    $0x3fd5555555555555, %rax
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

    # Outer loop over tsteps
.outer_loop:
    # ---------------------------------------------------------
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3  for i=1..n-2
    # ---------------------------------------------------------
    # Vector part (4 doubles per iteration)
    movq    %r15, %r9         # vector loop counter
    movq    $1, %r8           # i = 1
    testq   %r9, %r9
    jz      .phase1_scalar

.phase1_vector:
    vmovupd -8(%r13, %r8, 8), %ymm0     # A[i-1]
    vmovupd   (%r13, %r8, 8), %ymm1     # A[i]
    vmovupd  8(%r13, %r8, 8), %ymm2     # A[i+1]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%r14, %r8, 8)       # B[i]

    addq    $4, %r8
    decq    %r9
    jnz     .phase1_vector

    # Scalar remainder part
.phase1_scalar:
    movq    %rbp, %r10        # scalar loop counter
    testq   %r10, %r10
    jz      .phase2_vector

.phase1_scalar_loop:
    vmovsd  -8(%r13, %r8, 8), %xmm0     # A[i-1]
    vmovsd    (%r13, %r8, 8), %xmm1     # A[i]
    vmovsd   8(%r13, %r8, 8), %xmm2     # A[i+1]

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0

    vmovsd  %xmm0, (%r14, %r8, 8)       # B[i]

    addq    $1, %r8
    decq    %r10
    jnz     .phase1_scalar_loop

    # ---------------------------------------------------------
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for i=1..n-2
    # ---------------------------------------------------------
    # Vector part
.phase2_vector:
    movq    %r15, %r9         # vector loop counter
    movq    $1, %r8           # i = 1
    testq   %r9, %r9
    jz      .phase2_scalar

.phase2_vector_loop:
    vmovupd -8(%r14, %r8, 8), %ymm0     # B[i-1]
    vmovupd   (%r14, %r8, 8), %ymm1     # B[i]
    vmovupd  8(%r14, %r8, 8), %ymm2     # B[i+1]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%r13, %r8, 8)       # A[i]

    addq    $4, %r8
    decq    %r9
    jnz     .phase2_vector_loop

    # Scalar remainder part
.phase2_scalar:
    movq    %rbp, %r10        # scalar loop counter
    testq   %r10, %r10
    jz      .outer_loop_next

.phase2_scalar_loop:
    vmovsd  -8(%r14, %r8, 8), %xmm0     # B[i-1]
    vmovsd    (%r14, %r8, 8), %xmm1     # B[i]
    vmovsd   8(%r14, %r8, 8), %xmm2     # B[i+1]

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0

    vmovsd  %xmm0, (%r13, %r8, 8)       # A[i]

    addq    $1, %r8
    decq    %r10
    jnz     .phase2_scalar_loop

    # ---------------------------------------------------------
    # Next outer iteration
    # ---------------------------------------------------------
.outer_loop_next:
    decq    %rbx
    jnz     .outer_loop

    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size jacobi1d, .-jacobi1d
