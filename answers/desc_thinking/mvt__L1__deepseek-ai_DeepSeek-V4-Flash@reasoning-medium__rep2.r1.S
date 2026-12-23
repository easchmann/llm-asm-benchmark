/* mvt.s - implementation of void mvt(long n, double *x1, double *x2,
 *           const double *y_1, const double *y_2, const double *A)
 * AT&T syntax, x86-64, System V ABI, using SSE/AVX/AVX2.
 */

.text
.globl mvt

mvt:
    /* save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15          /* r15 = n */
    testq %r15, %r15
    jz   .Ldone              /* n == 0 -> nothing to do */

    /* ================= Row loop: x1[i] += sum_j A[i*n+j] * y_1[j] ================= */
    xorl %r12d, %r12d        /* i = 0 */
.Lrow_outer:
    cmpq %r15, %r12
    je   .Lrow_done

    /* r13 = &A[i*n] */
    movq %r12, %rax
    imulq %r15, %rax
    leaq (%r9, %rax, 8), %r13

    vxorpd %ymm0, %ymm0, %ymm0   /* ymm0 = 0 (vector accumulator) */

    /* n4 = n / 4 */
    movq %r15, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz   .Lrow_scalar_init    /* if n4 == 0, go directly to scalar loop */

    /* vector loop over j, 4 at a time */
    movq %rax, %rbx           /* vector iteration counter */
    xorl %r14d, %r14d         /* j = 0 */
.Lrow_vec_loop:
    vmovupd (%rcx, %r14, 8), %ymm1   /* y_1[j..j+3] */
    vmovupd (%r13, %r14, 8), %ymm2   /* A[i*n + j..j+3] */
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %r14
    decq %rbx
    jnz  .Lrow_vec_loop

    /* horizontal reduction of ymm0 to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* r14 now equals n4*4, the start of the tail */
    jmp  .Lrow_scalar_tail

.Lrow_scalar_init:
    xorl %r14d, %r14d         /* j = 0 */
    /* fall through */

.Lrow_scalar_tail:
    cmpq %r15, %r14
    jge  .Lrow_add            /* if j >= n, sum complete */

.Lrow_scalar_loop:
    movsd (%rcx, %r14, 8), %xmm1
    movsd (%r13, %r14, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r14
    cmpq %r15, %r14
    jl   .Lrow_scalar_loop

.Lrow_add:
    /* x1[i] += sum */
    movq %r12, %rax
    imulq $8, %rax
    leaq (%rsi, %rax), %rax
    vaddsd (%rax), %xmm0, %xmm0
    vmovsd %xmm0, (%rax)

    incq %r12
    jmp  .Lrow_outer

.Lrow_done:

    /* ================= Column loop: x2[i] += sum_j A[j*n+i] * y_2[j] =================
       Implemented as: for each row j, for each column i:
       x2[i] += A[j*n+i] * y_2[j]   (row‑major, cache friendly)
    */
    xorl %r12d, %r12d         /* j = 0 */
.Lcol_outer:
    cmpq %r15, %r12
    je   .Lcol_done

    /* r13 = &A[j*n] */
    movq %r12, %rax
    imulq %r15, %rax
    leaq (%r9, %rax, 8), %r13

    /* broadcast y_2[j] to ymm0 (and xmm0 contains the scalar value) */
    movsd (%r8, %r12, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* n4 = n / 4 */
    movq %r15, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz   .Lcol_scalar_init   /* if n4 == 0, go directly to scalar loop */

    /* vector loop over i, 4 at a time */
    movq %rax, %rbx          /* vector iteration counter */
    xorl %r14d, %r14d        /* i = 0 */
.Lcol_vec_loop:
    vmovupd (%r13, %r14, 8), %ymm1   /* A[j*n + i..i+3] */
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdx, %r14, 8), %ymm2   /* x2[i..i+3] */
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx, %r14, 8)   /* store back */
    addq $4, %r14
    decq %rbx
    jnz  .Lcol_vec_loop

    /* r14 now equals n4*4, the start of the tail */
    jmp  .Lcol_scalar_tail

.Lcol_scalar_init:
    xorl %r14d, %r14d        /* i = 0 */
    /* fall through */

.Lcol_scalar_tail:
    cmpq %r15, %r14
    jge  .Lcol_next_row

.Lcol_scalar_loop:
    movsd (%r13, %r14, 8), %xmm1   /* A[j*n+i] */
    mulsd %xmm0, %xmm1             /* * y_2[j] (xmm0 low contains y_2[j]) */
    movsd (%rdx, %r14, 8), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdx, %r14, 8)
    incq %r14
    cmpq %r15, %r14
    jl   .Lcol_scalar_loop

.Lcol_next_row:
    incq %r12
    jmp  .Lcol_outer

.Lcol_done:

.Ldone:
    /* restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
