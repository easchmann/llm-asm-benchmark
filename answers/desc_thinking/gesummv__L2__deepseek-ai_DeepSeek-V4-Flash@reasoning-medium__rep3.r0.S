    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load x and y from stack (after 5 pushes -> offsets 56 and 64) */
    movq 56(%rsp), %r10   /* x */
    movq 64(%rsp), %r11   /* y */

    /* r12 = n */
    movq %rdi, %r12

    /* Preserve alpha and beta */
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    /* If n == 0 (should not happen) */
    testq %r12, %r12
    jz .Ldone

    /* r9 = n * 8 (row stride in bytes) */
    movq %r12, %r9
    shlq $3, %r9

    /* Initialize row pointers for A and B */
    movq %rcx, %r14       /* A row pointer */
    movq %r8, %r15        /* B row pointer */

    xor %r13d, %r13d      /* i = 0 */

.Lrow_loop:
    /* Zero vector accumulators */
    vxorpd %ymm0, %ymm0, %ymm0   /* sum_a */
    vxorpd %ymm1, %ymm1, %ymm1   /* sum_b */

    /* rbx = largest multiple of 4 <= n */
    movq %r12, %rbx
    andq $-4, %rbx

    xor %edx, %edx        /* j = 0 */

    /* Vectorized inner loop (4 doubles at a time) */
    cmpq %rbx, %rdx
    jge .Lvector_done
.Lvector_loop:
    vmovupd (%r14,%rdx,8), %ymm2   /* A[i][j..j+3] */
    vmovupd (%r15,%rdx,8), %ymm3   /* B[i][j..j+3] */
    vmovupd (%r10,%rdx,8), %ymm4   /* x[j..j+3] */

    vmulpd %ymm2, %ymm4, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0     /* sum_a += A * x */

    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1     /* sum_b += B * x */

    addq $4, %rdx
    cmpq %rbx, %rdx
    jl .Lvector_loop

.Lvector_done:
    /* Horizontal reduce sum_a (ymm0) to xmm0 low 64 bits */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* Horizontal reduce sum_b (ymm1) to xmm1 low 64 bits */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    /* Tail scalar loop (0..3 remaining elements) */
    movq %r12, %rcx
    subq %rbx, %rcx       /* tail_count = n - rbx */
    testq %rcx, %rcx
    jz .Ltail_done

    movq %rbx, %rdx       /* j = rbx */
.Ltail_loop:
    movsd (%r14,%rdx,8), %xmm2   /* A[i][j] */
    movsd (%r15,%rdx,8), %xmm3   /* B[i][j] */
    movsd (%r10,%rdx,8), %xmm4   /* x[j] */

    mulsd %xmm4, %xmm2
    addsd %xmm2, %xmm0           /* sum_a += A * x */

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm1           /* sum_b += B * x */

    incq %rdx
    decq %rcx
    jnz .Ltail_loop

.Ltail_done:
    /* y[i] = alpha * sum_a + beta * sum_b */
    vmovsd %xmm14, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm15, %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%r13,8)

    /* Advance row pointers to next row */
    addq %r9, %r14
    addq %r9, %r15

    incq %r13
    cmpq %r12, %r13
    jl .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gesummv, .-gesummv
