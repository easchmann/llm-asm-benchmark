/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * 2D Jacobi iteration using AVX2 (256-bit) vectorization.
 * Updates interior points of matrices A and B alternately.
 * Row-major storage: element (i,j) at index i*n + j.
 * Border elements (i=0, i=n-1, j=0, j=n-1) are not modified.
 */

.section .text
.align 16
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Argument setup (System V AMD64 ABI):
     * rdi = tsteps
     * rsi = n
     * rdx = A
     * rcx = B
     */
    movq    %rdi, %r12        /* tsteps */
    movq    %rsi, %r13        /* n */
    movq    %rdx, %r14        /* A */
    movq    %rcx, %r15        /* B */

    /* Precompute constants */
    vmovsd  .LC0(%rip), %xmm0          /* Load 0.2 (double) */
    vbroadcastsd %xmm0, %ymm0          /* Broadcast 0.2 to all 4 lanes */

    /* Loop over time steps */
    testq   %r12, %r12
    jle     .Ldone

.Ltstep_loop:
    /* ================================================================
     * Phase 1: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] +
     *                              A[i+1][j] + A[i-1][j])
     * ================================================================ */

    /* Loop over interior rows i = 1 to n-2 */
    movq    $1, %rbx                /* i = 1 */

.Lrow_loop_B:
    /* Check if i <= n-2 */
    movq    %r13, %rax
    subq    $2, %rax                /* n-2 */
    cmpq    %rax, %rbx
    jg      .Lrow_loop_B_done

    /* Calculate base addresses for row i-1, i, i+1 */
    movq    %rbx, %rax
    imulq   %r13, %rax              /* i * n */
    leaq    (%r14,%rax,8), %r8      /* A + i*n (row i) */
    leaq    (%r15,%rax,8), %rdi     /* B + i*n (destination row i) */

    /* Row i-1 */
    leaq    -1(%rbx), %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %r11     /* A + (i-1)*n */

    /* Row i+1 */
    leaq    1(%rbx), %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %rbp     /* A + (i+1)*n */

    /* Save i for next row calculation */
    movq    %rbx, %rsi

    /* Vectorized inner loop over j = 1 to n-2, step 4 */
    /* Number of interior columns: n-2 */
    movq    %r13, %rcx
    subq    $2, %rcx                /* n-2 */
    xorq    %rax, %rax              /* j offset = 0 */

.Lvec_loop_B:
    cmpq    %rcx, %rax
    jge     .Lscalar_loop_B

    /* Load 5 stencils (4-wide each):
     * center: A[i][j:j+3]
     * left:   A[i][j-1:j+2]
     * right:  A[i][j+1:j+4]
     * up:     A[i-1][j:j+3]
     * down:   A[i+1][j:j+3]
     */
    vmovupd (%r8,%rax,8), %ymm1     /* center */
    vmovupd -8(%r8,%rax,8), %ymm2   /* left (j-1) */
    vmovupd 8(%r8,%rax,8), %ymm3    /* right (j+1) */
    vmovupd (%r11,%rax,8), %ymm4    /* up */
    vmovupd (%rbp,%rax,8), %ymm5    /* down */

    /* Sum: center + left + right + up + down */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store to B[i][j:j+3] (j starts at 1, so offset 8 from row start) */
    vmovupd %ymm1, 8(%rdi,%rax,8)

    addq    $4, %rax
    jmp     .Lvec_loop_B

.Lscalar_loop_B:
    /* Handle remaining columns (n-2) % 4 */
    cmpq    %rcx, %rax
    jge     .Lrow_loop_B_next

.Lscalar_inner_B:
    /* Scalar computation for one element at column j = %rax + 1 */
    /* Addresses relative to row i start (%r8) */
    movsd   (%r8,%rax,8), %xmm1     /* center A[i][j] */
    movsd   -8(%r8,%rax,8), %xmm2   /* left A[i][j-1] */
    addsd   %xmm2, %xmm1
    movsd   8(%r8,%rax,8), %xmm2    /* right A[i][j+1] */
    addsd   %xmm2, %xmm1
    movsd   (%r11,%rax,8), %xmm2    /* up A[i-1][j] */
    addsd   %xmm2, %xmm1
    movsd   (%rbp,%rax,8), %xmm2    /* down A[i+1][j] */
    addsd   %xmm2, %xmm1

    /* Multiply by 0.2 */
    vmulsd  %xmm0, %xmm1, %xmm1

    /* Store to B[i][j] */
    movsd   %xmm1, 8(%rdi,%rax,8)

    incq    %rax
    cmpq    %rcx, %rax
    jl      .Lscalar_inner_B

.Lrow_loop_B_next:
    /* Next row: i = i + 1 */
    movq    %rsi, %rbx
    incq    %rbx
    jmp     .Lrow_loop_B

.Lrow_loop_B_done:

    /* ================================================================
     * Phase 2: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] +
     *                              B[i+1][j] + B[i-1][j])
     * ================================================================ */

    movq    $1, %rbx                /* i = 1 */

.Lrow_loop_A:
    movq    %r13, %rax
    subq    $2, %rax                /* n-2 */
    cmpq    %rax, %rbx
    jg      .Lrow_loop_A_done

    /* Base addresses for B rows */
    movq    %rbx, %rax
    imulq   %r13, %rax              /* i * n */
    leaq    (%r15,%rax,8), %r8      /* B + i*n (row i) */
    leaq    (%r14,%rax,8), %rdi     /* A + i*n (destination row i) */

    /* Row i-1 */
    leaq    -1(%rbx), %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r11     /* B + (i-1)*n */

    /* Row i+1 */
    leaq    1(%rbx), %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %rbp     /* B + (i+1)*n */

    /* Save i for next row calculation */
    movq    %rbx, %rsi

    /* Vectorized inner loop */
    movq    %r13, %rcx
    subq    $2, %rcx                /* n-2 */
    xorq    %rax, %rax              /* j offset = 0 */

.Lvec_loop_A:
    cmpq    %rcx, %rax
    jge     .Lscalar_loop_A

    vmovupd (%r8,%rax,8), %ymm1     /* center */
    vmovupd -8(%r8,%rax,8), %ymm2   /* left (j-1) */
    vmovupd 8(%r8,%rax,8), %ymm3    /* right (j+1) */
    vmovupd (%r11,%rax,8), %ymm4    /* up */
    vmovupd (%rbp,%rax,8), %ymm5    /* down */

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, 8(%rdi,%rax,8)

    addq    $4, %rax
    jmp     .Lvec_loop_A

.Lscalar_loop_A:
    cmpq    %rcx, %rax
    jge     .Lrow_loop_A_next

.Lscalar_inner_A:
    movsd   (%r8,%rax,8), %xmm1     /* center B[i][j] */
    movsd   -8(%r8,%rax,8), %xmm2   /* left B[i][j-1] */
    addsd   %xmm2, %xmm1
    movsd   8(%r8,%rax,8), %xmm2    /* right B[i][j+1] */
    addsd   %xmm2, %xmm1
    movsd   (%r11,%rax,8), %xmm2    /* up B[i-1][j] */
    addsd   %xmm2, %xmm1
    movsd   (%rbp,%rax,8), %xmm2    /* down B[i+1][j] */
    addsd   %xmm2, %xmm1

    vmulsd  %xmm0, %xmm1, %xmm1

    movsd   %xmm1, 8(%rdi,%rax,8)

    incq    %rax
    cmpq    %rcx, %rax
    jl      .Lscalar_inner_A

.Lrow_loop_A_next:
    movq    %rsi, %rbx
    incq    %rbx
    jmp     .Lrow_loop_A

.Lrow_loop_A_done:

    /* Next time step */
    decq    %r12
    jnz     .Ltstep_loop

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 8
.LC0:
    .long 0x9A3D70A4          /* 0.2 in IEEE 754 double precision (low 32 bits) */
    .long 0x3FC99999          /* 0.2 in IEEE 754 double precision (high 32 bits) */

.align 8
.size jacobi2d, .Ldone - jacobi2d

