    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    /* Preserve callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    /* Allocate stack space for alpha and beta */
    subq $16, %rsp

    /* Store alpha and beta for later use */
    vmovsd %xmm0, (%rsp)     /* alpha */
    vmovsd %xmm1, 8(%rsp)    /* beta */

    /* Load arguments */
    movq %rdi, %r12          /* n */
    movq %rsi, %r15          /* A (row pointer, updated each outer iteration) */
    movq %rdx, %r14          /* B (row pointer, updated each outer iteration) */
    movq %r8, %r13           /* x */
    movq %r9, %rbx           /* y */

    /* i = 0 */
    xorl %r8d, %r8d

.Louter:
    /* if (i >= n) goto end */
    cmpq %r12, %r8
    jge .Louter_end

    /* Initialize inner loop */
    xorl %r9d, %r9d          /* j = 0 */
    vxorpd %ymm0, %ymm0, %ymm0   /* sumA_vec = 0 */
    vxorpd %ymm1, %ymm1, %ymm1   /* sumB_vec = 0 */

    /* Check if remaining elements >= 4 */
    movq %r12, %rax
    subq %r9, %rax           /* remaining = n - j */
    cmpq $4, %rax
    jl .Lscalar

.Lvector:
    /* Load x[j..j+3], A[i][j..j+3], B[i][j..j+3] */
    vmovupd (%r13,%r9,8), %ymm2   /* x */
    vmovupd (%r15,%r9,8), %ymm3   /* A */
    vmovupd (%r14,%r9,8), %ymm4   /* B */

    /* sumA_vec += A * x */
    vmulpd %ymm2, %ymm3, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    /* sumB_vec += B * x */
    vmulpd %ymm2, %ymm4, %ymm6
    vaddpd %ymm6, %ymm1, %ymm1

    /* j += 4 */
    addq $4, %r9
    movq %r12, %rax
    subq %r9, %rax
    cmpq $4, %rax
    jge .Lvector

.Lscalar:
    /* Tail sums (scalar) */
    vxorpd %xmm5, %xmm5, %xmm5   /* sumA_tail = 0 */
    vxorpd %xmm6, %xmm6, %xmm6   /* sumB_tail = 0 */

    /* if (j >= n) go to reduce */
    cmpq %r12, %r9
    jge .Lreduce

.Ltail:
    vmovsd (%r13,%r9,8), %xmm7   /* x[j] */
    vmovsd (%r15,%r9,8), %xmm8   /* A[i][j] */
    vmovsd (%r14,%r9,8), %xmm9   /* B[i][j] */

    /* sumA_tail += A[i][j] * x[j] */
    vmulsd %xmm7, %xmm8, %xmm8
    vaddsd %xmm8, %xmm5, %xmm5

    /* sumB_tail += B[i][j] * x[j] */
    vmulsd %xmm7, %xmm9, %xmm9
    vaddsd %xmm9, %xmm6, %xmm6

    incq %r9
    cmpq %r12, %r9
    jl .Ltail

.Lreduce:
    /* Reduce sumA_vec (ymm0) to a scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm5, %xmm0, %xmm0

    /* Reduce sumB_vec (ymm1) to a scalar in xmm1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm1, %xmm2, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm6, %xmm1, %xmm1

    /* y[i] = alpha * sumA + beta * sumB */
    vmovsd (%rsp), %xmm2          /* alpha */
    vmovsd 8(%rsp), %xmm3         /* beta */
    vmulsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx,%r8,8)    /* store to y[i] */

    /* Advance A and B row pointers by n * 8 bytes */
    leaq (%r15,%r12,8), %r15
    leaq (%r14,%r12,8), %r14

    incq %r8
    jmp .Louter

.Louter_end:
    vzeroupper
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size gesummv, .-gesummv
