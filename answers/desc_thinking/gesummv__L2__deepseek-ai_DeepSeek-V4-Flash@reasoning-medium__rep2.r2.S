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

    /* Reserve space for alpha and beta */
    subq $16, %rsp
    movsd %xmm0, (%rsp)      /* alpha */
    movsd %xmm1, 8(%rsp)     /* beta */

    /* Move arguments to callee-saved registers.
       Correct SysV argument mapping:
       rdi = n, xmm0 = alpha, xmm1 = beta,
       rsi = A, rdx = B, rcx = tmp,
       stack: x at 72(%rsp), y at 80(%rsp) after the pushes+sub. */
    movq %rdi, %r12          /* n */
    movq %rsi, %r13          /* A */
    movq %rdx, %r14          /* B */
    movq %rcx, %r15          /* tmp (unused) */

    movq 72(%rsp), %rbx      /* x */
    movq 80(%rsp), %rbp      /* y */

    /* Initialize row pointers */
    movq %r13, %rsi          /* rowA = A */
    movq %r14, %rdi          /* rowB = B */
    xorl %eax, %eax          /* i = 0 */

.Louter:
    cmpq %r12, %rax
    jae .Ldone

    /* Reset x pointer for current row */
    movq %rbx, %r8

    /* Zero accumulators */
    vxorpd %ymm0, %ymm0, %ymm0   /* sumA = 0 */
    vxorpd %ymm1, %ymm1, %ymm1   /* sumB = 0 */

    /* Process 4 doubles at a time */
    movq %r12, %rdx
    shrq $2, %rdx
    testq %rdx, %rdx
    jz .Linner_done

.Linner:
    vmovupd (%rsi), %ymm2      /* A[i][j..j+3] */
    vmovupd (%rdi), %ymm3      /* B[i][j..j+3] */
    vmovupd (%r8),  %ymm4      /* x[j..j+3]    */
    vmulpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    addq $32, %rsi
    addq $32, %rdi
    addq $32, %r8
    decq %rdx
    jnz .Linner

.Linner_done:
    /* Horizontal sum for sumA (ymm0) */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm5

    /* Horizontal sum for sumB (ymm1) */
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd %xmm3, %xmm1, %xmm6

    /* Remainder (n % 4) */
    movq %r12, %rdx
    andq $3, %rdx
    jz .Lno_remainder

.Lremainder:
    movsd (%rsi), %xmm2
    movsd (%r8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm5

    movsd (%rdi), %xmm2
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm6

    addq $8, %rsi
    addq $8, %rdi
    addq $8, %r8
    decq %rdx
    jnz .Lremainder

.Lno_remainder:
    /* Compute y[i] = alpha*sumA + beta*sumB */
    movsd (%rsp), %xmm0
    mulsd %xmm5, %xmm0
    movsd 8(%rsp), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0

    /* Store to y[i] */
    leaq (%rbp,%rax,8), %rdx
    movsd %xmm0, (%rdx)

    incq %rax
    jmp .Louter

.Ldone:
    vzeroupper

    /* Restore stack and registers */
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv
