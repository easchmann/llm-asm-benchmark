.text
.globl atax
.type atax, @function

/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * y = A^T (A x)
 *
 * m: rdi, n: rsi, A: rdx, x: rcx, y: r8, tmp: r9
 * Uses SSE2 / AVX / AVX2, no AVX-512.
 * Does not call other functions.
 */

atax:
    /* Save callee-saved registers */
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to callee-saved registers for stability */
    movq %rdi, %r12          /* m */
    movq %rsi, %r13          /* n */
    movq %rdx, %r14          /* A */
    movq %rcx, %r15          /* x */
    /* y = %r8, tmp = %r9 */

    /* ------------------------------------------------------------
     * Part 1: tmp = A * x
     * for i = 0..m-1
     *   sum = 0
     *   for j = 0..n-1
     *     sum += A[i*n+j] * x[j]
     *   tmp[i] = sum
     * ------------------------------------------------------------ */
    xorq %r11, %r11          /* i = 0 */
    xorq %r10, %r10          /* row_offset (in bytes) = 0 */

.Ltmp_loop_i:
    vxorpd %ymm0, %ymm0, %ymm0   /* sum = 0.0 (vector accumulator) */
    xorq %rbx, %rbx              /* j = 0 */

    /* Vector loop for j = 0..n-4 (if n >= 4) */
    movq %r13, %rax
    subq $4, %rax               /* rax = n - 4 */
    testq %rax, %rax
    jle  .Ltmp_vector_done       /* if n < 4, skip vector loop */

.Ltmp_vector_loop:
    cmp %rax, %rbx
    jg  .Ltmp_vector_done        /* if j > n-4, exit */

    /* Load x[j..j+3] and A[i][j..j+3] */
    leaq (%r15,%rbx,8), %rsi              /* &x[j] */
    leaq (%r14,%r10,%rbx,8), %rdi         /* &A[i][j] */
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1            /* ymm1 = x * A */
    vaddpd %ymm1, %ymm0, %ymm0            /* accumulator += product */

    addq $4, %rbx
    jmp  .Ltmp_vector_loop

.Ltmp_vector_done:
    /* Reduce ymm0 to scalar sum in xmm0[0] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* Scalar remainder for j = n_mod_4 .. n-1 */
.Ltmp_scalar_loop:
    cmp %r13, %rbx
    jge .Ltmp_scalar_done

    leaq (%r14,%r10,%rbx,8), %rdi
    leaq (%r15,%rbx,8), %rsi
    movsd (%rdi), %xmm1
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rbx
    jmp  .Ltmp_scalar_loop

.Ltmp_scalar_done:
    /* Store tmp[i] */
    movsd %xmm0, (%r9,%r11,8)

    /* Advance row_offset by n*8 bytes */
    imulq $8, %r13, %rax
    addq %rax, %r10
    incq %r11
    cmp  %r12, %r11
    jl   .Ltmp_loop_i

    /* ------------------------------------------------------------
     * Part 2: y = A^T * tmp
     * Zero y first
     * ------------------------------------------------------------ */
    xorq %rbx, %rbx
    vxorpd %xmm0, %xmm0, %xmm0
.Lzero_loop:
    cmp %r13, %rbx
    jge .Lzero_done
    movsd %xmm0, (%r8,%rbx,8)
    incq %rbx
    jmp  .Lzero_loop
.Lzero_done:

    /* y[j] += A[i][j] * tmp[i] for each i, j */
    xorq %r11, %r11          /* i = 0 */
    xorq %r10, %r10          /* row_offset = 0 */

.Lytmp_loop_i:
    movsd (%r9,%r11,8), %xmm0    /* t = tmp[i] */
    vbroadcastsd %xmm0, %ymm1    /* ymm1 = {t,t,t,t} */

    xorq %rbx, %rbx              /* j = 0 */

    /* Vector loop for j = 0..n-4 */
    movq %r13, %rax
    subq $4, %rax
    testq %rax, %rax
    jle  .Lytmp_vector_done

.Lytmp_vector_loop:
    cmp %rax, %rbx
    jg  .Lytmp_vector_done

    /* load A[i][j..j+3] */
    leaq (%r14,%r10,%rbx,8), %rdi
    vmovupd (%rdi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2     /* product = A * t */

    /* load y[j..j+3] and update */
    leaq (%r8,%rbx,8), %rsi
    vmovupd (%rsi), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3     /* y += product */
    vmovupd %ymm3, (%rsi)

    addq $4, %rbx
    jmp  .Lytmp_vector_loop

.Lytmp_vector_done:
    /* Scalar remainder */
.Lytmp_scalar_loop:
    cmp %r13, %rbx
    jge .Lytmp_scalar_done

    leaq (%r14,%r10,%rbx,8), %rdi
    movsd (%rdi), %xmm2
    mulsd %xmm0, %xmm2             /* A[i][j] * t */
    leaq (%r8,%rbx,8), %rsi
    movsd (%rsi), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rsi)

    incq %rbx
    jmp  .Lytmp_scalar_loop

.Lytmp_scalar_done:
    /* Advance row_offset */
    imulq $8, %r13, %rax
    addq %rax, %r10
    incq %r11
    cmp  %r12, %r11
    jl   .Lytmp_loop_i

    /* Cleanup and return */
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size atax, .-atax
.section .note.GNU-stack,"",@progbits
