.section .text
.globl jacobi1d
.type jacobi1d, @function

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 * Repeats tsteps times:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
 * Boundary elements (0 and n-1) of both arrays remain unchanged.
 *
 * Uses AVX2 (4 doubles per vector). Falls back to scalar for the tail.
 */
jacobi1d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Registers:
     * rdi = tsteps (outer loop counter)
     * rbx = A
     * r13 = B
     * r12 = m = n-2   (number of interior elements)
     * r14 = m % 4     (remainder)
     * r15 = m / 4     (number of vector blocks)
     */
    movq   %rdx, %rbx              /* A */
    movq   %rcx, %r13              /* B */
    movq   %rsi, %r12
    subq   $2, %r12                /* m = n-2 */
    movq   %r12, %r14
    andq   $3, %r14                /* remainder = m % 4 */
    movq   %r12, %r15
    shrq   $2, %r15                /* vec_blocks = m / 4 */

    /* Constant 1/3 for vector and scalar */
    vbroadcastsd .L1_3(%rip), %ymm15   /* vector 1/3 */
    vmovsd        .L1_3(%rip), %xmm14  /* scalar 1/3 */

.L_tsteps:
    testq  %rdi, %rdi
    jz     .L_done

    /* ---------- Update B ---------- */
    /* Vectorized part: 4 elements per iteration */
    movq   %rbx, %r8               /* left   = A[0..3]    */
    leaq   8(%r8), %r9             /* middle = A[1..4]    */
    leaq   16(%r8), %r10           /* right  = A[2..5]    */
    leaq   8(%r13), %r11           /* dest   = B[1..4]    */

    movq   %r15, %rcx
    testq  %rcx, %rcx
    jz     .L_b_tail

.L_b_vec:
    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd (%r10), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    decq    %rcx
    jnz     .L_b_vec

.L_b_tail:
    /* Scalar tail for B */
    movq   %rbx, %r8
    imulq  $32, %r15, %rsi         /* byte offset = 32*vec_blocks */
    addq   %rsi, %r8               /* left   = A + 32*vec_blocks */
    leaq   8(%r8), %r9             /* middle */
    leaq   16(%r8), %r10           /* right  */
    leaq   8(%r13), %r11
    addq   %rsi, %r11              /* dest   = B + 8 + 32*vec_blocks */

    movq   %r14, %rcx
    testq  %rcx, %rcx
    jz     .L_b_done

.L_b_scalar:
    vmovsd (%r8), %xmm0
    vaddsd (%r9), %xmm0, %xmm0
    vaddsd (%r10), %xmm0, %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%r11)

    addq   $8, %r8
    addq   $8, %r9
    addq   $8, %r10
    addq   $8, %r11
    decq   %rcx
    jnz    .L_b_scalar

.L_b_done:

    /* ---------- Update A ---------- */
    /* Use the just-updated B as source, A as destination */
    movq   %r13, %r8               /* left   = B[0..3]    */
    leaq   8(%r8), %r9             /* middle = B[1..4]    */
    leaq   16(%r8), %r10           /* right  = B[2..5]    */
    leaq   8(%rbx), %r11           /* dest   = A[1..4]    */

    movq   %r15, %rcx
    testq  %rcx, %rcx
    jz     .L_a_tail

.L_a_vec:
    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd (%r10), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    decq    %rcx
    jnz     .L_a_vec

.L_a_tail:
    /* Scalar tail for A */
    movq   %r13, %r8
    imulq  $32, %r15, %rsi
    addq   %rsi, %r8               /* left   = B + 32*vec_blocks */
    leaq   8(%r8), %r9
    leaq   16(%r8), %r10
    leaq   8(%rbx), %r11
    addq   %rsi, %r11              /* dest   = A + 8 + 32*vec_blocks */

    movq   %r14, %rcx
    testq  %rcx, %rcx
    jz     .L_a_done

.L_a_scalar:
    vmovsd (%r8), %xmm0
    vaddsd (%r9), %xmm0, %xmm0
    vaddsd (%r10), %xmm0, %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%r11)

    addq   $8, %r8
    addq   $8, %r9
    addq   $8, %r10
    addq   $8, %r11
    decq   %rcx
    jnz    .L_a_scalar

.L_a_done:
    decq   %rdi                   /* --tsteps */
    jmp    .L_tsteps

.L_done:
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    ret

.section .rodata
.align 8
.L1_3:
    .double 0.33333333333333333333
