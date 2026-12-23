.section .rodata
.align 32
inv3:
    .double 0.3333333333333333, 0.3333333333333333, 0.3333333333333333, 0.3333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load constant 1/3 into ymm4
    vmovapd inv3(%rip), %ymm4

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # Compute n_interior = n - 2
    movq    %r13, %rbx
    subq    $2, %rbx            # rbx = n-2
    movq    %rbx, %rbp
    shrq    $2, %rbp            # rbp = vector_count (number of full 4-element vectors)
    andq    $3, %rbx            # rbx = remainder (0..3)

    testq   %r12, %r12
    jz      .Ldone

.Ltsteps_loop:
    # ============================================================
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i=1..n-2
    # src = A (r14), dst = B (r15)
    # ============================================================
    movq    %r14, %r8           # src = A
    movq    %r15, %r9           # dst = B
    leaq    8(%r8), %rsi        # rsi = &src[1]
    leaq    8(%r9), %rdi        # rdi = &dst[1]
    movq    %rbp, %r10          # vector loop counter
    testq   %r10, %r10
    jz      .Lphase1_scalar

.Lvec_loop1:
    vmovupd -8(%rsi), %ymm0     # src[i-1 .. i+2]
    vmovupd (%rsi), %ymm1       # src[i   .. i+3]
    vmovupd 8(%rsi), %ymm2      # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3 # multiply by 1/3
    vmovupd %ymm3, (%rdi)       # store 4 results
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r10
    jnz     .Lvec_loop1

.Lphase1_scalar:
    movq    %rbx, %r10          # remainder counter
    testq   %r10, %r10
    jz      .Lphase1_done

.Lscalar_loop1:
    vmovsd  -8(%rsi), %xmm0
    vaddsd  (%rsi), %xmm0, %xmm0
    vaddsd  8(%rsi), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r10
    jnz     .Lscalar_loop1

.Lphase1_done:

    # ============================================================
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i=1..n-2
    # src = B (r15), dst = A (r14)
    # ============================================================
    movq    %r15, %r8           # src = B
    movq    %r14, %r9           # dst = A
    leaq    8(%r8), %rsi        # rsi = &src[1]
    leaq    8(%r9), %rdi        # rdi = &dst[1]
    movq    %rbp, %r10          # vector loop counter
    testq   %r10, %r10
    jz      .Lphase2_scalar

.Lvec_loop2:
    vmovupd -8(%rsi), %ymm0
    vmovupd (%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r10
    jnz     .Lvec_loop2

.Lphase2_scalar:
    movq    %rbx, %r10
    testq   %r10, %r10
    jz      .Lphase2_done

.Lscalar_loop2:
    vmovsd  -8(%rsi), %xmm0
    vaddsd  (%rsi), %xmm0, %xmm0
    vaddsd  8(%rsi), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r10
    jnz     .Lscalar_loop2

.Lphase2_done:

    decq    %r12
    jnz     .Ltsteps_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
