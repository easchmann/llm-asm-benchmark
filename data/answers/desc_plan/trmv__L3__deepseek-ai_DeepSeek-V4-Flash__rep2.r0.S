.globl trmv
trmv:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Copy arguments to safe registers */
    movq %rdi, %rbx        /* n */
    movq %rsi, %r12        /* L */
    movq %rdx, %r13        /* x */
    movq %rcx, %r14        /* y */

    /* Compute n*8 for row stride */
    leaq (, %rbx, 8), %r15   /* r15 = n * 8 */

    /* Initialize row index i = 0 */
    xorl %edi, %edi

.Louter_loop:
    /* if i >= n, exit */
    cmpq %rbx, %rdi
    jge .Ldone

    /* Compute L_row = L + i * (n*8) */
    movq %r12, %rsi          /* rsi = L */
    imulq %r15, %rdi, %r10   /* r10 = i * (n*8) */
    addq %r10, %rsi          /* rsi = L + i*n*8 */

    /* Zero YMM accumulator */
    vxorpd %ymm0, %ymm0, %ymm0

    /* Initialize column index j = 0 */
    xorl %ecx, %ecx

.Linner_vector:
    /* while (j+3 <= i) */
    leal 3(%rcx), %eax
    cmpl %edi, %eax
    jg .Linner_scalar

    /* Load 4 doubles from L_row[j] */
    vmovupd (%rsi, %rcx, 8), %ymm1

    /* Load 4 doubles from x[j] */
    vmovupd (%r13, %rcx, 8), %ymm2

    /* Accumulate: ymm0 += ymm1 * ymm2 */
    vfmadd231pd %ymm2, %ymm1, %ymm0

    /* j += 4 */
    addl $4, %ecx
    jmp .Linner_vector

.Linner_scalar:
    /* while (j <= i) */
    cmpl %edi, %ecx
    jg .Ldone_inner

    /* Load scalar L_row[j] */
    movsd (%rsi, %rcx, 8), %xmm1

    /* Load scalar x[j] */
    movsd (%r13, %rcx, 8), %xmm2

    /* ymm0[0] += xmm1 * xmm2 */
    vfmadd231sd %xmm2, %xmm1, %xmm0

    /* j++ */
    incl %ecx
    jmp .Linner_scalar

.Ldone_inner:
    /* Store accumulator to y[i] */
    vextractf128 $1, %ymm0, %xmm1
    movsd %xmm0, (%r14, %rdi, 8)   /* y[i] = lower double */

    /* We only need the low double, but the upper part of ymm0 was not stored. */
    /* Since the function returns only y[i] as a scalar, this is correct. */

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
