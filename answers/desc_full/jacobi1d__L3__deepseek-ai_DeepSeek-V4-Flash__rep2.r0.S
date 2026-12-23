    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Indexes
    movq    %rsi, %r12           # r12 = n
    leaq    -2(%r12), %r13       # r13 = n-2 (number of interior elements)
    shrq    $3, %r13             # r13 = floor((n-2)/8) vector iterations
    testq   %r13, %r13
    je      .Lscalar_loop_prep

    # Pointer adjustments for vector loops
    leaq    8(%rdx), %r14        # r14 = &A[1]
    leaq    8(%rcx), %r15        # r15 = &B[1]

    # Main tstep loop
    movq    %rdi, %rbx           # rbx = tsteps counter
.Ltstep_loop:
    # Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3  (i = 1..n-2)
    movq    %r13, %r8            # r8 = vector count
    xorq    %r9, %r9             # r9 = offset (bytes)
    vzeroupper

.LB_loop:
    vmovupd (%r14,%r9), %ymm0    # A[i-1]
    vmovupd 8(%r14,%r9), %ymm1   # A[i]
    vmovupd 16(%r14,%r9), %ymm2  # A[i+1]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .L_third(%rip), %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%r9)   # B[i]
    addq    $32, %r9
    decq    %r8
    jnz     .LB_loop

    # Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3  (i = 1..n-2)
    movq    %r13, %r8
    xorq    %r9, %r9

.LA_loop:
    vmovupd (%r15,%r9), %ymm0    # B[i-1]
    vmovupd 8(%r15,%r9), %ymm1   # B[i]
    vmovupd 16(%r15,%r9), %ymm2  # B[i+1]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .L_third(%rip), %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%r9)   # A[i]
    addq    $32, %r9
    decq    %r8
    jnz     .LA_loop

    decq    %rbx
    jnz     .Ltstep_loop
    jmp     .Lscalar_loop_prep

.Lscalar_loop_prep:
    # Handle remaining elements (n-2) % 8
    movq    %r12, %rax
    subq    $2, %rax
    andq    $7, %rax
    jz      .Ldone

    # Pointer for scalar loop start at interior index (vector_done + 1)
    movq    %r13, %r8
    shlq    $3, %r8
    leaq    8(%rdx,%r8), %r14   # &A[vector_count*8 + 1]
    leaq    8(%rcx,%r8), %r15   # &B[...]
    movq    %rax, %r9           # scalar count
    movq    %rdi, %rbx

.Lscalar_tstep:
    # B scalar step
    movq    %r9, %r10
    xorq    %r11, %r11
.Lscalar_B:
    movsd   -8(%r14,%r11,8), %xmm0
    addsd   (%r14,%r11,8), %xmm0
    addsd   8(%r14,%r11,8), %xmm0
    mulsd   .L_third_s(%rip), %xmm0
    movsd   %xmm0, (%r15,%r11,8)
    incq    %r11
    decq    %r10
    jnz     .Lscalar_B

    # A scalar step
    movq    %r9, %r10
    xorq    %r11, %r11
.Lscalar_A:
    movsd   -8(%r15,%r11,8), %xmm0
    addsd   (%r15,%r11,8), %xmm0
    addsd   8(%r15,%r11,8), %xmm0
    mulsd   .L_third_s(%rip), %xmm0
    movsd   %xmm0, (%r14,%r11,8)
    incq    %r11
    decq    %r10
    jnz     .Lscalar_A

    decq    %rbx
    jnz     .Lscalar_tstep

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 32
.L_third:
    .double 0.33333333333333333333
    .fill 3, 8, 0
.L_third_s:
    .double 0.33333333333333333333

    .size jacobi1d, .-jacobi1d
