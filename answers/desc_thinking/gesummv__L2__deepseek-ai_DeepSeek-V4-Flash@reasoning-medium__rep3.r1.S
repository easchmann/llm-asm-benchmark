    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    /* Save callee-saved integer registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Reserve stack space for alpha and beta */
    subq $16, %rsp
    movsd %xmm0, 0(%rsp)    /* alpha */
    movsd %xmm1, 8(%rsp)    /* beta */

    /* Move arguments to safe registers */
    movq %rdi, %r12          /* n   */
    movq %rsi, %r14          /* A   */
    movq %rdx, %r15          /* B   */
    movq %r8, %r10           /* x   */
    movq %r9, %r11           /* y   */

    testq %r12, %r12
    jz .Ldone

    /* r8 = row stride in bytes = n * 8 */
    movq %r12, %r8
    shlq $3, %r8

    /* i = 0 */
    xorq %r13, %r13

.Lrow_loop:
    /* Accumulators for A·x and B·x */
    vxorpd %ymm0, %ymm0, %ymm0   /* sum_a */
    vxorpd %ymm1, %ymm1, %ymm1   /* sum_b */

    /* rbx = largest multiple of 4 <= n */
    movq %r12, %rbx
    andq $-4, %rbx

    /* j = 0 */
    xorl %edx, %edx

    /* Vector loop (4 doubles at a time) */
    cmpq %rbx, %rdx
    jge .Lvector_done
.Lvector_loop:
    vmovupd (%r14,%rdx,8), %ymm2   /* A[i][j..j+3] */
    vmovupd (%r15,%rdx,8), %ymm3   /* B[i][j..j+3] */
    vmovupd (%r10,%rdx,8), %ymm4   /* x[j..j+3]    */

    vmulpd %ymm2, %ymm4, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0     /* sum_a += A * x */

    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1     /* sum_b += B * x */

    addq $4, %rdx
    cmpq %rbx, %rdx
    jl .Lvector_loop
.Lvector_done:

    /* Horizontal reduction of sum_a (ymm0) */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* Horizontal reduction of sum_b (ymm1) */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    /* Scalar tail loop (0..3 remaining elements) */
    movq %r12, %rdx
    subq %rbx, %rdx               /* tail_count = n - rbx */
    testq %rdx, %rdx
    jz .Ltail_done

    movq %rbx, %rcx               /* j = rbx */
.Ltail_loop:
    movsd (%r14,%rcx,8), %xmm2    /* A[i][j] */
    movsd (%r15,%rcx,8), %xmm3    /* B[i][j] */
    movsd (%r10,%rcx,8), %xmm4    /* x[j]    */

    mulsd %xmm4, %xmm2
    addsd %xmm2, %xmm0            /* sum_a += A * x */

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm1            /* sum_b += B * x */

    incq %rcx
    decq %rdx
    jnz .Ltail_loop
.Ltail_done:

    /* y[i] = alpha * sum_a + beta * sum_b */
    movsd 0(%rsp), %xmm2          /* alpha */
    movsd 8(%rsp), %xmm3          /* beta  */
    vmulsd %xmm0, %xmm2, %xmm2    /* alpha * sum_a */
    vmulsd %xmm1, %xmm3, %xmm3    /* beta * sum_b  */
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%r13,8)

    /* Advance to next row */
    addq %r8, %r14
    addq %r8, %r15
    incq %r13
    cmpq %r12, %r13
    jl .Lrow_loop

.Ldone:
    vzeroupper
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gesummv, .-gesummv
