    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r12           # r12 = n
    movq    %rdi, %rbx           # rbx = tsteps
    leaq    -2(%r12), %r13       # r13 = n-2 (interior count)
    
    # Vector count and scalar remainder
    movq    %r13, %r14
    shrq    $3, %r14             # r14 = vector_count = (n-2)/8
    movq    %r13, %r15
    andq    $7, %r15             # r15 = scalar_count = (n-2)%8
    
    # Pointer to start of interior: &A[1], &B[1]
    leaq    8(%rdx), %r8         # r8 = &A[1]
    leaq    8(%rcx), %r9         # r9 = &B[1]
    
    vzeroupper
    vmovupd .L_third(%rip), %ymm15   # load 1/3 vector

.Ltstep_loop:
    # Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    testq   %r14, %r14
    jz      .Lscalar_B_step
    
    movq    %r14, %r10
    xorq    %r11, %r11
.LB_vector:
    vmovupd (%r8,%r11), %ymm0        # A[i-1]
    vmovupd 8(%r8,%r11), %ymm1       # A[i]
    vmovupd 16(%r8,%r11), %ymm2      # A[i+1]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%r9,%r11)        # B[i]
    addq    $32, %r11
    decq    %r10
    jnz     .LB_vector
    
    # Scalar remainder for B step
    movq    %r15, %r10
    leaq    (%r8,%r14,8), %r11       # r11 = &A[1 + vector_count*8]
    leaq    (%r9,%r14,8), %r12       # r12 = &B[1 + vector_count*8]
.LB_scalar:
    movsd   -8(%r11), %xmm0
    addsd   (%r11), %xmm0
    addsd   8(%r11), %xmm0
    mulsd   .L_third_s(%rip), %xmm0
    movsd   %xmm0, (%r12)
    addq    $8, %r11
    addq    $8, %r12
    decq    %r10
    jnz     .LB_scalar
    
.Lscalar_B_step:
    # If no vectors, scalar only
    testq   %r14, %r14
    jnz     .Lafter_B
    movq    %r15, %r10
    movq    %r8, %r11
    movq    %r9, %r12
.LB_scalar_only:
    movsd   -8(%r11), %xmm0
    addsd   (%r11), %xmm0
    addsd   8(%r11), %xmm0
    mulsd   .L_third_s(%rip), %xmm0
    movsd   %xmm0, (%r12)
    addq    $8, %r11
    addq    $8, %r12
    decq    %r10
    jnz     .LB_scalar_only
.Lafter_B:

    # Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    testq   %r14, %r14
    jz      .Lscalar_A_step
    
    movq    %r14, %r10
    xorq    %r11, %r11
.LA_vector:
    vmovupd (%r9,%r11), %ymm0        # B[i-1]
    vmovupd 8(%r9,%r11), %ymm1       # B[i]
    vmovupd 16(%r9,%r11), %ymm2      # B[i+1]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r11)        # A[i]
    addq    $32, %r11
    decq    %r10
    jnz     .LA_vector
    
    # Scalar remainder for A step
    movq    %r15, %r10
    leaq    (%r9,%r14,8), %r11       # r11 = &B[1 + vector_count*8]
    leaq    (%r8,%r14,8), %r12       # r12 = &A[1 + vector_count*8]
.LA_scalar:
    movsd   -8(%r11), %xmm0
    addsd   (%r11), %xmm0
    addsd   8(%r11), %xmm0
    mulsd   .L_third_s(%rip), %xmm0
    movsd   %xmm0, (%r12)
    addq    $8, %r11
    addq    $8, %r12
    decq    %r10
    jnz     .LA_scalar
    
.Lscalar_A_step:
    # If no vectors, scalar only
    testq   %r14, %r14
    jnz     .Lafter_A
    movq    %r15, %r10
    movq    %r9, %r11
    movq    %r8, %r12
.LA_scalar_only:
    movsd   -8(%r11), %xmm0
    addsd   (%r11), %xmm0
    addsd   8(%r11), %xmm0
    mulsd   .L_third_s(%rip), %xmm0
    movsd   %xmm0, (%r12)
    addq    $8, %r11
    addq    $8, %r12
    decq    %r10
    jnz     .LA_scalar_only
.Lafter_A:

    decq    %rbx
    jnz     .Ltstep_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
.L_third:
    .double 0.33333333333333333333
    .fill 3, 8, 0
.L_third_s:
    .double 0.33333333333333333333
