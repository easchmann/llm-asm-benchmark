/* gesummv: void gesummv(long n, double alpha, double beta,
                        const double *A, const double *B, double *tmp,
                        const double *x, double *y) */
.text
.globl gesummv
.type gesummv, @function

gesummv:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load arguments into callee-saved / stable registers */
    movq %rdi, %r12          /* n */
    movq %rdx, %r13          /* A */
    movq %rcx, %r14          /* B */
    movq %r8,  %rbx          /* tmp (not used; kept for symmetry) */
    movq %r9,  %r15          /* x */

    /* y is 8th argument, at 56(%rsp) after 6 pushes */
    movq 56(%rsp), %rbp      /* y */

    /* Keep alpha and beta in xmm2, xmm3 */
    vmovaps %xmm0, %xmm2     /* alpha */
    vmovaps %xmm1, %xmm3     /* beta */

    /* i = 0 */
    xorl %edi, %edi

.Louter_loop:
    /* if (i >= n) goto done */
    cmpq %r12, %rdi
    jge .Ldone

    /* Compute row pointer: i*n */
    movq %rdi, %rax
    imulq %r12, %rax
    leaq (%r13,%rax,8), %r8   /* A_row = A + i*n * 8 */
    leaq (%r14,%rax,8), %rcx  /* B_row = B + i*n * 8 */

    /* Vector accumulators for tmp and y */
    vxorpd %ymm4, %ymm4, %ymm4   /* tmp_vec = 0 */
    vxorpd %ymm5, %ymm5, %ymm5   /* y_vec   = 0 */

    /* Scalar accumulators for remainder */
    vxorpd %xmm0, %xmm0, %xmm0   /* tmp_scalar = 0 */
    vxorpd %xmm1, %xmm1, %xmm1   /* y_scalar   = 0 */

    /* j = 0 */
    xorl %r9d, %r9d

    /* vector_count = n & ~3 */
    movq %r12, %r10
    andq $-4, %r10

    /* If j >= vector_count, skip vector loop */
    cmpq %r10, %r9
    jge .Lvec_end

.Lvec_loop:
    /* Load x[j..j+3], A_row[j..j+3], B_row[j..j+3] */
    vmovupd (%r15,%r9,8), %ymm6
    vmovupd (%r8,%r9,8), %ymm7
    vmovupd (%rcx,%r9,8), %ymm8

    /* tmp_vec += A * x */
    vmulpd %ymm6, %ymm7, %ymm9
    vaddpd %ymm9, %ymm4, %ymm4

    /* y_vec += B * x */
    vmulpd %ymm6, %ymm8, %ymm9
    vaddpd %ymm9, %ymm5, %ymm5

    addq $4, %r9
    cmpq %r10, %r9
    jl .Lvec_loop

.Lvec_end:
    /* Scalar remainder */
    cmpq %r12, %r9
    jge .Lafter_scalar

.Lscalar_loop:
    /* Load A_row[j], B_row[j], x[j] */
    vmovsd (%r8,%r9,8), %xmm6
    vmovsd (%rcx,%r9,8), %xmm7
    vmovsd (%r15,%r9,8), %xmm8

    /* tmp_scalar += A * x */
    vmulsd %xmm6, %xmm8, %xmm6
    vaddsd %xmm6, %xmm0, %xmm0

    /* y_scalar += B * x */
    vmulsd %xmm7, %xmm8, %xmm7
    vaddsd %xmm7, %xmm1, %xmm1

    incq %r9
    cmpq %r12, %r9
    jl .Lscalar_loop

.Lafter_scalar:
    /* Horizontal sum of vector tmp (ymm4) */
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vmovhlps %xmm4, %xmm4, %xmm7
    vaddsd %xmm7, %xmm4, %xmm4

    /* Horizontal sum of vector y (ymm5) */
    vextractf128 $1, %ymm5, %xmm6
    vaddpd %xmm6, %xmm5, %xmm5
    vmovhlps %xmm5, %xmm5, %xmm7
    vaddsd %xmm7, %xmm5, %xmm5

    /* Add scalar remainders */
    vaddsd %xmm0, %xmm4, %xmm4   /* tmp_total */
    vaddsd %xmm1, %xmm5, %xmm5   /* y_total   */

    /* y[i] = alpha * tmp_total + beta * y_total */
    vmulpd %xmm2, %xmm4, %xmm6
    vmulpd %xmm3, %xmm5, %xmm7
    vaddpd %xmm6, %xmm7, %xmm8

    /* Store result to y[i] */
    vmovsd %xmm8, (%rbp,%rdi,8)

    /* i++ */
    incq %rdi
    jmp .Louter_loop

.Ldone:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv
