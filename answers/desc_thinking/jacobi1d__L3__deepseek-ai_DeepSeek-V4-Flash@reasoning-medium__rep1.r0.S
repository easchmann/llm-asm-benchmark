    .text
.globl jacobi1d
.type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
# Implementation uses AVX2 (ymm) for the main loop and SSE2 (xmm) for the tail.

.section .rodata
.align 8
.L_1_3:
    .double 0.33333333333333333333

.text
.align 16
jacobi1d:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers (they are preserved across calls)
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # If tsteps == 0, exit immediately
    testq   %r12, %r12
    jz      .L_done

.L_tloop:
    # ---------------------------------------------
    # Update B:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # for i = 1 .. n-2
    # ---------------------------------------------
    movq    $1, %rbx            # i = 1
    movq    %r13, %r11
    subq    $5, %r11            # r11 = n - 5   (last i that allows a full vector of 4)
    cmpq    %r11, %rbx
    jg      .L_b_scalar         # if i > n-5, skip vector loop

    # Vector constant: ymm0 = 1/3 replicated
    vbroadcastsd .L_1_3(%rip), %ymm0

.L_b_vec_loop:
    # Load A[i-1 .. i+2]
    movq    %r14, %rdx
    leaq    -8(%rdx,%rbx,8), %rdx   # A + (i-1)*8
    vmovupd (%rdx), %ymm1

    # Load A[i .. i+3]
    leaq    (%r14,%rbx,8), %rdx
    vmovupd (%rdx), %ymm2

    # Load A[i+1 .. i+4]
    leaq    8(%rdx), %rdx
    vmovupd (%rdx), %ymm3

    # sum = v1 + v2 + v3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1

    # multiply by 1/3
    vmulpd  %ymm0, %ymm1, %ymm1

    # store B[i .. i+3]
    leaq    (%r15,%rbx,8), %rdx
    vmovupd %ymm1, (%rdx)

    addq    $4, %rbx            # i += 4
    cmpq    %r11, %rbx
    jle     .L_b_vec_loop

.L_b_scalar:
    # Tail (i in [1, n-2])
    movq    %r13, %rax
    subq    $2, %rax            # rax = n-2
    cmpq    %rax, %rbx
    jg      .L_b_done

    # Load scalar 1/3 constant
    vmovsd  .L_1_3(%rip), %xmm0

.L_b_scalar_loop:
    # sum = A[i-1] + A[i] + A[i+1]
    movq    %r14, %rdx
    leaq    -8(%rdx,%rbx,8), %rdx
    vmovsd  (%rdx), %xmm1
    leaq    (%r14,%rbx,8), %rdx
    vaddsd  (%rdx), %xmm1, %xmm1
    leaq    8(%rdx), %rdx
    vaddsd  (%rdx), %xmm1, %xmm1

    # divide by 3 (multiply by 1/3)
    vmulsd  %xmm0, %xmm1, %xmm1

    # store B[i]
    leaq    (%r15,%rbx,8), %rdx
    vmovsd  %xmm1, (%rdx)

    incq    %rbx
    cmpq    %rax, %rbx
    jle     .L_b_scalar_loop

.L_b_done:

    # ---------------------------------------------
    # Update A:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # for i = 1 .. n-2
    # ---------------------------------------------
    movq    $1, %rbx            # i = 1
    movq    %r13, %r11
    subq    $5, %r11            # r11 = n-5
    cmpq    %r11, %rbx
    jg      .L_a_scalar

    vbroadcastsd .L_1_3(%rip), %ymm0

.L_a_vec_loop:
    # Load B[i-1 .. i+2]
    movq    %r15, %rdx
    leaq    -8(%rdx,%rbx,8), %rdx   # B + (i-1)*8
    vmovupd (%rdx), %ymm1

    # Load B[i .. i+3]
    leaq    (%r15,%rbx,8), %rdx
    vmovupd (%rdx), %ymm2

    # Load B[i+1 .. i+4]
    leaq    8(%rdx), %rdx
    vmovupd (%rdx), %ymm3

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1

    vmulpd  %ymm0, %ymm1, %ymm1

    # store A[i .. i+3]
    leaq    (%r14,%rbx,8), %rdx
    vmovupd %ymm1, (%rdx)

    addq    $4, %rbx
    cmpq    %r11, %rbx
    jle     .L_a_vec_loop

.L_a_scalar:
    movq    %r13, %rax
    subq    $2, %rax            # rax = n-2
    cmpq    %rax, %rbx
    jg      .L_a_done

    vmovsd  .L_1_3(%rip), %xmm0

.L_a_scalar_loop:
    # sum = B[i-1] + B[i] + B[i+1]
    movq    %r15, %rdx
    leaq    -8(%rdx,%rbx,8), %rdx
    vmovsd  (%rdx), %xmm1
    leaq    (%r15,%rbx,8), %rdx
    vaddsd  (%rdx), %xmm1, %xmm1
    leaq    8(%rdx), %rdx
    vaddsd  (%rdx), %xmm1, %xmm1

    vmulsd  %xmm0, %xmm1, %xmm1

    leaq    (%r14,%rbx,8), %rdx
    vmovsd  %xmm1, (%rdx)

    incq    %rbx
    cmpq    %rax, %rbx
    jle     .L_a_scalar_loop

.L_a_done:

    # Decrement tsteps and continue outer loop
    decq    %r12
    jnz     .L_tloop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size jacobi1d, .-jacobi1d
