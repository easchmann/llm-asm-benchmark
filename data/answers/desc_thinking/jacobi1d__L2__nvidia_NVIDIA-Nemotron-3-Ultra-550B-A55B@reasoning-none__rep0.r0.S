/*
 * Jacobi 1D stencil implementation in x86-64 assembly with AVX2 support
 * 
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 * 
 * Computes tsteps of 3-point Jacobi iteration:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 * for i = 1 to n-2
 * 
 * Calling convention: System V AMD64 ABI
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

.section .text
.align 16
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    /* Function prologue - save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Save AVX registers if needed (callee-saved in some ABIs, but we'll save YMM6-15 if used) */
    /* We'll use YMM0-5 for computation, YMM6 for 1/3 constant */
    
    /* Load arguments */
    movq    %rdi, %r8          /* r8 = tsteps */
    movq    %rsi, %r9          /* r9 = n */
    movq    %rdx, %r10         /* r10 = A */
    movq    %rcx, %r11         /* r11 = B */
    
    /* Check if n < 3 (no interior points) */
    cmpq    $3, %r9
    jl      .Ldone
    
    /* Compute number of interior elements: n - 2 */
    movq    %r9, %rax
    subq    $2, %rax           /* rax = n - 2 */
    
    /* Check if we can use vectorized path (at least 4 elements for AVX2) */
    cmpq    $4, %rax
    jl      .Lscalar_loop
    
    /* Vectorized path using AVX2 (4 doubles per YMM register) */
    
    /* Load 1/3 constant into YMM6 */
    vmovsd  .LC_one_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm6
    
    /* Compute number of vector iterations: (n-2) / 4 */
    movq    %rax, %r12
    shrq    $2, %r12           /* r12 = (n-2) / 4 */
    
    /* Compute remainder elements */
    movq    %rax, %r13
    andq    $3, %r13           /* r13 = (n-2) % 4 */
    
    /* Pointers to interior elements (offset by 1) */
    leaq    8(%r10), %r14      /* r14 = &A[1] */
    leaq    8(%r11), %r15      /* r15 = &B[1] */
    
    /* Outer loop over tsteps */
    testq   %r8, %r8
    jle     .Ldone
    
.Ltsteps_loop:
    /* First half-step: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 */
    /* Process vector chunks */
    testq   %r12, %r12
    jz      .Lfirst_scalar
    
    movq    %r12, %rbx         /* rbx = vector iteration counter */
    xorq    %rax, %rax         /* rax = index offset */
    
.Lfirst_vector_loop:
    /* Load A[i-1], A[i], A[i+1] using unaligned loads */
    vmovupd (%r14,%rax), %ymm0           /* A[i] */
    vmovupd -8(%r14,%rax), %ymm1         /* A[i-1] */
    vmovupd 8(%r14,%rax), %ymm2          /* A[i+1] */
    
    /* Sum: A[i-1] + A[i] + A[i+1] */
    vaddpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    
    /* Multiply by 1/3 */
    vmulpd  %ymm6, %ymm1, %ymm1
    
    /* Store to B[i] */
    vmovupd %ymm1, (%r15,%rax)
    
    addq    $32, %rax            /* Advance by 4 doubles = 32 bytes */
    decq    %rbx
    jnz     .Lfirst_vector_loop
    
.Lfirst_scalar:
    /* Handle remainder elements for first half-step */
    testq   %r13, %r13
    jz      .Lsecond_half
    
    leaq    (%r14,%rax), %rdi    /* rdi = &A[1 + 4*vec_count] */
    leaq    (%r15,%rax), %rsi    /* rsi = &B[1 + 4*vec_count] */
    movq    %r13, %rcx           /* rcx = remainder count */
    
.Lfirst_scalar_loop:
    vmovsd  -8(%rdi), %xmm0      /* A[i-1] */
    vaddsd  (%rdi), %xmm0, %xmm0 /* + A[i] */
    vaddsd  8(%rdi), %xmm0, %xmm0 /* + A[i+1] */
    vmulsd  %xmm6, %xmm0, %xmm0  /* * 1/3 */
    vmovsd  %xmm0, (%rsi)        /* B[i] */
    
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lfirst_scalar_loop
    
.Lsecond_half:
    /* Second half-step: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 */
    /* Process vector chunks */
    testq   %r12, %r12
    jz      .Lsecond_scalar
    
    movq    %r12, %rbx
    xorq    %rax, %rax
    
.Lsecond_vector_loop:
    vmovupd (%r15,%rax), %ymm0           /* B[i] */
    vmovupd -8(%r15,%rax), %ymm1         /* B[i-1] */
    vmovupd 8(%r15,%rax), %ymm2          /* B[i+1] */
    
    vaddpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm6, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rax)
    
    addq    $32, %rax
    decq    %rbx
    jnz     .Lsecond_vector_loop
    
.Lsecond_scalar:
    /* Handle remainder elements for second half-step */
    testq   %r13, %r13
    jz      .Ltsteps_next
    
    leaq    (%r14,%rax), %rdi    /* rdi = &A[1 + 4*vec_count] */
    leaq    (%r15,%rax), %rsi    /* rsi = &B[1 + 4*vec_count] */
    movq    %r13, %rcx
    
.Lsecond_scalar_loop:
    vmovsd  -8(%rsi), %xmm0      /* B[i-1] */
    vaddsd  (%rsi), %xmm0, %xmm0 /* + B[i] */
    vaddsd  8(%rsi), %xmm0, %xmm0 /* + B[i+1] */
    vmulsd  %xmm6, %xmm0, %xmm0  /* * 1/3 */
    vmovsd  %xmm0, (%rdi)        /* A[i] */
    
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lsecond_scalar_loop
    
.Ltsteps_next:
    decq    %r8
    jnz     .Ltsteps_loop
    
    jmp     .Ldone
    
    /* Scalar fallback for small arrays */
.Lscalar_loop:
    /* r8 = tsteps, r9 = n, r10 = A, r11 = B */
    /* n >= 3 guaranteed */
    movsd   .LC_one_third(%rip), %xmm6
    
.Lscalar_tsteps:
    /* First half-step: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 */
    movq    $1, %rax             /* i = 1 */
    subq    $1, %r9              /* n-1 */
    
.Lscalar_first:
    vmovsd  -8(%r10,%rax,8), %xmm0    /* A[i-1] */
    vaddsd  (%r10,%rax,8), %xmm0, %xmm0   /* + A[i] */
    vaddsd  8(%r10,%rax,8), %xmm0, %xmm0  /* + A[i+1] */
    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)    /* B[i] */
    
    incq    %rax
    cmpq    %r9, %rax
    jl      .Lscalar_first
    
    /* Second half-step: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 */
    movq    $1, %rax
    
.Lscalar_second:
    vmovsd  -8(%r11,%rax,8), %xmm0    /* B[i-1] */
    vaddsd  (%r11,%rax,8), %xmm0, %xmm0   /* + B[i] */
    vaddsd  8(%r11,%rax,8), %xmm0, %xmm0  /* + B[i+1] */
    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rax,8)    /* A[i] */
    
    incq    %rax
    cmpq    %r9, %rax
    jl      .Lscalar_second
    
    decq    %r8
    jnz     .Lscalar_tsteps
    
.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 16
.LC_one_third:
    .long   0x55555555      /* 1/3 as double: 0.33333333333333331 */
    .long   0x3FD55555
    .long   0x55555555      /* Broadcast to all 4 lanes */
    .long   0x3FD55555
    .long   0x55555555
    .long   0x3FD55555
    .long   0x55555555
    .long   0x3FD55555

.size jacobi1d, .-jacobi1d
