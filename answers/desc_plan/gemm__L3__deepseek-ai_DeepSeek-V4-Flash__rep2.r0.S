    .text
    .globl gemm
    .type gemm, @function

gemm:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments:
       rdi = ni
       rsi = nj
       rdx = nk
       xmm0 = alpha
       xmm1 = beta
       rcx = C
       r8  = A
       r9  = B */

    /* Broadcast alpha and beta to ymm registers */
    vbroadcastsd %xmm0, %ymm8    /* ymm8 = alpha */
    vbroadcastsd %xmm1, %ymm9    /* ymm9 = beta */

    /* Loop over rows i = 0 .. ni-1 */
    xorl %ebp, %ebp              /* i = 0 */
.Lrow_loop:
    cmpq %rdi, %rbp              /* i < ni ? */
    jge .Ldone

    /* Compute A_row = A + i*nk*8 */
    movq %r8, %r14               /* r14 = A */
    movq %rdx, %rax              /* rax = nk */
    imulq %rbp, %rax             /* rax = i*nk */
    leaq (%r14,%rax,8), %r14     /* r14 = A + i*nk*8 */

    /* Compute C_row = C + i*nj*8 */
    movq %rcx, %r10              /* r10 = C */
    movq %rsi, %rax              /* rax = nj */
    imulq %rbp, %rax             /* rax = i*nj */
    leaq (%r10,%rax,8), %r10     /* r10 = C + i*nj*8 */

    /* j0 = 0 */
    xorl %r12d, %r12d            /* j0 = 0 */

    /* Main vector loop: while (j0 + 8 <= nj) */
.Lj_loop:
    leaq 8(%r12), %rax           /* rax = j0 + 8 */
    cmpq %rsi, %rax              /* j0+8 <= nj ? */
    jg .Lj_tail

    /* Initialize accumulator ymm0 = 0 */
    vxorps %ymm0, %ymm0, %ymm0

    /* B_col = B + j0*8  (for k=0) */
    movq %r9, %r15              /* r15 = B */
    leaq (%r15,%r12,8), %r15    /* r15 = B + j0*8 */

    /* k = 0 */
    xorl %r13d, %r13d           /* k = 0 */

.Lk_loop_vec:
    cmpq %rdx, %r13             /* k < nk ? */
    jge .Lk_done_vec

    /* load A[i][k] from r14 + k*8 */
    movq %r13, %rax
    shlq $3, %rax               /* k*8 */
    vbroadcastsd (%r14,%rax), %ymm1

    /* load B[k][j0..j0+7] from r15 */
    vmovupd (%r15), %ymm2

    /* ymm0 += ymm1 * ymm2 */
    vfmadd231pd %ymm2, %ymm1, %ymm0

    /* advance r15 to next row of B: += nj*8 */
    movq %rsi, %rax
    shlq $3, %rax               /* nj*8 */
    addq %rax, %r15

    /* k++ */
    incq %r13
    jmp .Lk_loop_vec

.Lk_done_vec:
    /* Scale accumulator by alpha: ymm0 *= alpha */
    vmulpd %ymm8, %ymm0, %ymm0

    /* Load C chunk: C_row + j0*8 */
    leaq (%r10,%r12,8), %rax
    vmovupd (%rax), %ymm3

    /* Scale C by beta: ymm3 *= beta */
    vmulpd %ymm9, %ymm3, %ymm3

    /* Add the product: ymm3 += ymm0 */
    vaddpd %ymm0, %ymm3, %ymm3

    /* Store back to C */
    vmovupd %ymm3, (%rax)

    /* j0 += 8 */
    addq $8, %r12
    jmp .Lj_loop

    /* Tail loop: handle remaining j0 < nj */
.Lj_tail:
    cmpq %rsi, %r12             /* j0 < nj ? */
    jge .Lnext_i

.Lj_tail_inner:
    /* scalar sum = 0.0 */
    vxorpd %xmm0, %xmm0, %xmm0

    /* B_col = B + (k*nj + j0)*8, but we iterate k */
    movq %r12, %rax             /* j0 */
    shlq $3, %rax               /* j0*8 */
    movq %r9, %r15              /* B_base */
    addq %rax, %r15             /* r15 = B + j0*8 */

    /* k = 0 */
    xorl %r13d, %r13d

.Lk_loop_scalar:
    cmpq %rdx, %r13             /* k < nk ? */
    jge .Lk_done_scalar

    /* load A[i][k] from r14 + k*8 */
    movq %r13, %rax
    shlq $3, %rax               /* k*8 */
    movsd (%r14,%rax), %xmm1    /* xmm1 = A[i][k] */

    /* load B[k][j0] from r15 */
    movsd (%r15), %xmm2

    /* sum += A[i][k] * B[k][j0] */
    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    /* advance r15 to next row of B: += nj*8 */
    movq %rsi, %rax
    shlq $3, %rax               /* nj*8 */
    addq %rax, %r15

    /* k++ */
    incq %r13
    jmp .Lk_loop_scalar

.Lk_done_scalar:
    /* result = alpha * sum */
    vmulsd %xmm8, %xmm0, %xmm0

    /* load C[i][j0] */
    leaq (%r10,%r12,8), %rax
    movsd (%rax), %xmm3

    /* C[i][j0] *= beta */
    vmulsd %xmm9, %xmm3, %xmm3

    /* C[i][j0] += alpha*sum */
    vaddsd %xmm0, %xmm3, %xmm3

    /* store back */
    movsd %xmm3, (%rax)

    /* j0++ */
    incq %r12
    cmpq %rsi, %r12
    jl .Lj_tail_inner

.Lnext_i:
    /* i++ */
    incq %rbp
    jmp .Lrow_loop

.Ldone:
    /* restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size gemm, .-gemm
