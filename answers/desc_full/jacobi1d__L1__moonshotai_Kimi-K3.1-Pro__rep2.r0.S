    .section .rodata
    .p2align 3
.LC_three:
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    # Arguments:
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A
    #   rcx = B
    #
    # There are n-2 interior elements.  Process four at a time with AVX,
    # followed by a scalar tail of at most three elements.

    movq    %rsi, %r8
    subq    $2, %r8                 # r8 = n - 2
    movq    %r8, %r9
    shrq    $2, %r9                 # r9 = number of four-element vectors
    andq    $3, %r8                 # r8 = scalar tail length

    vbroadcastsd .LC_three(%rip), %ymm4

.Ltime_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3

    leaq    8(%rdx), %rax           # &A[1]
    leaq    8(%rcx), %r11           # &B[1]
    movq    %r9, %r10
    testq   %r10, %r10
    jz      .LB_tail_setup

.LB_vector_loop:
    vmovupd -8(%rax), %ymm0         # A[i-1 .. i+2]
    vaddpd  (%rax), %ymm0, %ymm0    # + A[i .. i+3]
    vaddpd  8(%rax), %ymm0, %ymm0   # + A[i+1 .. i+4]
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq    $32, %rax
    addq    $32, %r11
    decq    %r10
    jnz     .LB_vector_loop

.LB_tail_setup:
    movq    %r8, %r10
    testq   %r10, %r10
    jz      .LA_setup

.LB_scalar_loop:
    vmovsd  -8(%rax), %xmm0
    vaddsd  (%rax), %xmm0, %xmm0
    vaddsd  8(%rax), %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    addq    $8, %rax
    addq    $8, %r11
    decq    %r10
    jnz     .LB_scalar_loop

.LA_setup:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3

    leaq    8(%rcx), %rax           # &B[1]
    leaq    8(%rdx), %r11           # &A[1]
    movq    %r9, %r10
    testq   %r10, %r10
    jz      .LA_tail_setup

.LA_vector_loop:
    vmovupd -8(%rax), %ymm0         # B[i-1 .. i+2]
    vaddpd  (%rax), %ymm0, %ymm0    # + B[i .. i+3]
    vaddpd  8(%rax), %ymm0, %ymm0   # + B[i+1 .. i+4]
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq    $32, %rax
    addq    $32, %r11
    decq    %r10
    jnz     .LA_vector_loop

.LA_tail_setup:
    movq    %r8, %r10
    testq   %r10, %r10
    jz      .Lnext_timestep

.LA_scalar_loop:
    vmovsd  -8(%rax), %xmm0
    vaddsd  (%rax), %xmm0, %xmm0
    vaddsd  8(%rax), %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    addq    $8, %rax
    addq    $8, %r11
    decq    %r10
    jnz     .LA_scalar_loop

.Lnext_timestep:
    decq    %rdi
    jnz     .Ltime_loop

    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
