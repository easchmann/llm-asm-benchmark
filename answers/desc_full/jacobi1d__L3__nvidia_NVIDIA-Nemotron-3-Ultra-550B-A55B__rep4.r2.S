.section .rodata
.align 8
one_third:
    .double 0.33333333333333331  # 1.0/3.0

.section .text
.align 16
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

    # Arguments:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r13        # A
    movq    %rcx, %r12        # B

    # Compute vec_count = (n-2) / 4, store in rbp (callee-saved)
    movq    %r14, %rax
    subq    $2, %rax
    shrq    $2, %rax          # rax = vec_count
    movq    %rax, %rbp        # save vec_count in rbp

    # Broadcast 1/3 to all lanes of ymm0
    vbroadcastsd one_third(%rip), %ymm0

.L_tstep_loop:
    # ============================================================
    # Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i=1..n-2
    # ============================================================
    # Vectorized part (4 doubles per iteration)
    movq    %rbp, %rcx        # vec_count
    testq   %rcx, %rcx
    jz      .L_pass1_scalar

    # Set up pointers for the three source vectors and destination
    movq    %r13, %r8         # r8 = A + (i-1)*8, starts at A+0
    leaq    8(%r13), %r9      # r9 = A + i*8,       starts at A+8
    leaq    16(%r13), %r10    # r10 = A + (i+1)*8,  starts at A+16
    leaq    8(%r12), %r11     # r11 = B + i*8,      starts at B+8

.L_pass1_vec_loop:
    vmovupd (%r8), %ymm1      # A[i-1 .. i+2]
    vmovupd (%r9), %ymm2      # A[i   .. i+3]
    vmovupd (%r10), %ymm3     # A[i+1 .. i+4]
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)     # store to B[i .. i+3]

    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    decq    %rcx
    jnz     .L_pass1_vec_loop

# Scalar remainder for pass 1
.L_pass1_scalar:
    # rem_start = 1 + 4*vec_count, rem_end = n-2
    leaq    1(,%rbp,4), %rbx  # rbx = rem_start (index)
    movq    %r14, %rcx
    subq    $2, %rcx          # rcx = rem_end (index)
    cmpq    %rcx, %rbx
    jg      .L_pass1_done
.L_pass1_scalar_loop:
    vmovsd  -8(%r13,%rbx,8), %xmm1   # A[rbx-1]
    vmovsd  (%r13,%rbx,8), %xmm2     # A[rbx]
    vmovsd  8(%r13,%rbx,8), %xmm3    # A[rbx+1]
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rbx,8)     # B[rbx]
    incq    %rbx
    cmpq    %rcx, %rbx
    jle     .L_pass1_scalar_loop
.L_pass1_done:

    # ============================================================
    # Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i=1..n-2
    # ============================================================
    movq    %rbp, %rcx        # vec_count
    testq   %rcx, %rcx
    jz      .L_pass2_scalar

    movq    %r12, %r8         # r8 = B + (i-1)*8
    leaq    8(%r12), %r9      # r9 = B + i*8
    leaq    16(%r12), %r10    # r10 = B + (i+1)*8
    leaq    8(%r13), %r11     # r11 = A + i*8

.L_pass2_vec_loop:
    vmovupd (%r8), %ymm1
    vmovupd (%r9), %ymm2
    vmovupd (%r10), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)

    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    decq    %rcx
    jnz     .L_pass2_vec_loop

# Scalar remainder for pass 2
.L_pass2_scalar:
    # rem_start = 1 + 4*vec_count, rem_end = n-2
    leaq    1(,%rbp,4), %rbx  # rbx = rem_start
    movq    %r14, %rcx
    subq    $2, %rcx          # rcx = rem_end
    cmpq    %rcx, %rbx
    jg      .L_pass2_done
.L_pass2_scalar_loop:
    vmovsd  -8(%r12,%rbx,8), %xmm1   # B[rbx-1]
    vmovsd  (%r12,%rbx,8), %xmm2     # B[rbx]
    vmovsd  8(%r12,%rbx,8), %xmm3    # B[rbx+1]
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rbx,8)     # A[rbx]
    incq    %rbx
    cmpq    %rcx, %rbx
    jle     .L_pass2_scalar_loop
.L_pass2_done:

    decq    %r15
    jnz     .L_tstep_loop

    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
