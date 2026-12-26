.globl trmv
trmv:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Copy arguments: rdi=n, rsi=L, rdx=x, rcx=y */
    movq %rdi, %rbx        /* rbx = n */
    movq %rsi, %r12        /* r12 = L */
    movq %rdx, %r13        /* r13 = x */
    movq %rcx, %r14        /* r14 = y */

    /* Compute n*8 for row stride */
    leaq (, %rbx, 8), %r15   /* r15 = n * 8 */

    /* Initialize row index i = 0 */
    xorq %rdi, %rdi

.Louter_loop:
    /* if i >= n, exit */
    cmpq %rbx, %rdi
    jge .Ldone

    /* Compute L_row = L + i * (n*8) */
    movq %r12, %rsi          /* rsi = L */
    imulq %r15, %rdi, %r10   /* r10 = i * (n*8) */
    addq %r10, %rsi          /* rsi = L + i*n*8 */

    /* Zero accumulator */
    vxorpd %ymm0, %ymm0, %ymm0

    /* Initialize column index j = 0 */
    xorq %rcx, %rcx

.Linner_vector:
    /* while (j+3 <= i) */
    leaq 3(%rcx), %rax
    cmpq %rdi, %rax
    jg .Linner_scalar

    /* Load 4 doubles from L_row[j] */
    vmovupd (%rsi, %rcx, 8), %ymm1

    /* Load 4 doubles from x[j] */
    vmovupd (%r13, %rcx, 8), %ymm2

    /* Accumulate: ymm0 += ymm1 * ymm2 */
    vfmadd231pd %ymm2, %ymm1, %ymm0

    /* j += 4 */
    addq $4, %rcx
    jmp .Linner_vector

.Linner_scalar:
    /* while (j <= i) */
    cmpq %rdi, %rcx
    jg .Ldone_inner

    /* Load scalar L_row[j] and x[j] */
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%r13, %rcx, 8), %xmm2

    /* Scalar accumulate: accumulate into xmm0 (low part of ymm0) */
    vfmadd231sd %xmm2, %xmm1, %xmm0

    /* j++ */
    incq %rcx
    jmp .Linner_scalar

.Ldone_inner:
    /* Store accumulator to y[i] */
    movsd %xmm0, (%r14, %rdi, 8)   /* y[i] = lower double of ymm0 */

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
    ret
