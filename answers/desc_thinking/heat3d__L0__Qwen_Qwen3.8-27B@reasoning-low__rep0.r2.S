    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # Save arguments to callee-saved registers
    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r15      # r15 = A
    movq    %rcx, %rbx      # rbx = B

    # Compute byte strides
    movq    %r13, %r14
    shlq    $3, %r14         # r14 = n * 8 (j-stride)
    movq    %r13, %r10
    imulq   %r14, %r10       # r10 = n * n * 8 (i-stride)

    # Constants: 0.25 and 0.125 (computed at runtime)
    movabsq $0x3FC0000000000000, %r11
    vmovq   %r11, %xmm8
    vpbroadcastq %xmm8, %ymm8
    movabsq $0x3FB0000000000000, %r11
    vmovq   %r11, %xmm9
    vpbroadcastq %xmm9, %ymm9

.L_t_loop:
    # ============ Pass 1: A -> B ============
    movq    %r13, %rsi
    subq    $2, %rsi
    movq    $1, %r8
.L_i1:
    movq    %r13, %rdi
    subq    $2, %rdi
    movq    $1, %r9
.L_j1:
    # Compute byte offset = i*(n*n*8) + j*(n*8)
    movq    %r8, %rax
    imulq   %r10, %rax
    movq    %r9, %rdx
    imulq   %r14, %rdx
    addq    %rdx, %rax

    # Pointers to k=1
    leaq    8(%r15, %rax, 1), %rcx
    leaq    8(%rbx, %rax, 1), %r11

    # Vector k-loop: (n-2)/4 iterations
    movq    %r13, %rdx
    subq    $2, %rdx
    shrq    $2, %rdx
    jz      .L_svec1
.L_vec1:
    vmovupd -8(%rcx), %ymm0
    vmovupd (%rcx), %ymm1
    vmovupd 8(%rcx), %ymm2
    leaq    (%rcx, %r10, 1), %rbp
    vmovupd (%rbp), %ymm3
    movq    %rcx, %rbp
    subq    %r10, %rbp
    vmovupd (%rbp), %ymm4
    leaq    (%rcx, %r14, 1), %rbp
    vmovupd (%rbp), %ymm5
    movq    %rcx, %rbp
    subq    %r14, %rbp
    vmovupd (%rbp), %ymm6

    vaddpd  %ymm3, %ymm0, %ymm10
    vaddpd  %ymm4, %ymm2, %ymm11
    vaddpd  %ymm6, %ymm5, %ymm12
    vaddpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm12, %ymm10, %ymm10
    vmulpd  %ymm9, %ymm10, %ymm10
    vmulpd  %ymm8, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm10, %ymm10

    vmovupd %ymm10, (%r11)
    addq    $32, %rcx
    addq    $32, %r11
    decq    %rdx
    jnz     .L_vec1
.L_svec1:

    # Scalar k remainder: (n-2)%4 iterations
    movq    %r13, %rdx
    subq    $2, %rdx
    andq    $3, %rdx
    jz      .L_send1
.L_scl1:
    vmovsd  -8(%rcx), %xmm0
    vmovsd  (%rcx), %xmm1
    vmovsd  8(%rcx), %xmm2
    leaq    (%rcx, %r10, 1), %rbp
    vmovsd  (%rbp), %xmm3
    movq    %rcx, %rbp
    subq    %r10, %rbp
    vmovsd  (%rbp), %xmm4
    leaq    (%rcx, %r14, 1), %rbp
    vmovsd  (%rbp), %xmm5
    movq    %rcx, %rbp
    subq    %r14, %rbp
    vmovsd  (%rbp), %xmm6

    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  %xmm0, (%r11)
    addq    $8, %rcx
    addq    $8, %r11
    decq    %rdx
    jnz     .L_scl1
.L_send1:

    incq    %r9
    decq    %rdi
    jnz     .L_j1
    incq    %r8
    decq    %rsi
    jnz     .L_i1

    # ============ Pass 2: B -> A ============
    movq    %r13, %rsi
    subq    $2, %rsi
    movq    $1, %r8
.L_i2:
    movq    %r13, %rdi
    subq    $2, %rdi
    movq    $1, %r9
.L_j2:
    movq    %r8, %rax
    imulq   %r10, %rax
    movq    %r9, %rdx
    imulq   %r14, %rdx
    addq    %rdx, %rax

    leaq    8(%rbx, %rax, 1), %rcx
    leaq    8(%r15, %rax, 1), %r11

    # Vector k-loop
    movq    %r13, %rdx
    subq    $2, %rdx
    shrq    $2, %rdx
    jz      .L_svec2
.L_vec2:
    vmovupd -8(%rcx), %ymm0
    vmovupd (%rcx), %ymm1
    vmovupd 8(%rcx), %ymm2
    leaq    (%rcx, %r10, 1), %rbp
    vmovupd (%rbp), %ymm3
    movq    %rcx, %rbp
    subq    %r10, %rbp
    vmovupd (%rbp), %ymm4
    leaq    (%rcx, %r14, 1), %rbp
    vmovupd (%rbp), %ymm5
    movq    %rcx, %rbp
    subq    %r14, %rbp
    vmovupd (%rbp), %ymm6

    vaddpd  %ymm3, %ymm0, %ymm10
    vaddpd  %ymm4, %ymm2, %ymm11
    vaddpd  %ymm6, %ymm5, %ymm12
    vaddpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm12, %ymm10, %ymm10
    vmulpd  %ymm9, %ymm10, %ymm10
    vmulpd  %ymm8, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm10, %ymm10

    vmovupd %ymm10, (%r11)
    addq    $32, %rcx
    addq    $32, %r11
    decq    %rdx
    jnz     .L_vec2
.L_svec2:

    # Scalar k remainder
    movq    %r13, %rdx
    subq    $2, %rdx
    andq    $3, %rdx
    jz      .L_send2
.L_scl2:
    vmovsd  -8(%rcx), %xmm0
    vmovsd  (%rcx), %xmm1
    vmovsd  8(%rcx), %xmm2
    leaq    (%rcx, %r10, 1), %rbp
    vmovsd  (%rbp), %xmm3
    movq    %rcx, %rbp
    subq    %r10, %rbp
    vmovsd  (%rbp), %xmm4
    leaq    (%rcx, %r14, 1), %rbp
    vmovsd  (%rbp), %xmm5
    movq    %rcx, %rbp
    subq    %r14, %rbp
    vmovsd  (%rbp), %xmm6

    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  %xmm0, (%r11)
    addq    $8, %rcx
    addq    $8, %r11
    decq    %rdx
    jnz     .L_scl2
.L_send2:

    incq    %r9
    decq    %rdi
    jnz     .L_j2
    incq    %r8
    decq    %rsi
    jnz     .L_i2

    decq    %r12
    jnz     .L_t_loop

    vzeroupper
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbp
    ret

    .size heat3d, .-heat3d
