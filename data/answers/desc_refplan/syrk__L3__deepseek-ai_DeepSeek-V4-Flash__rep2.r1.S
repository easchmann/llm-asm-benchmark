.section .text
.globl syrk
.type syrk, @function

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    vzeroupper

    /* rdi = n, rsi = m, rdx = C, rcx = A */
    /* xmm0 = alpha, xmm1 = beta */

    /* Save m in r15, and m & -4 in rbx */
    movq %rsi, %r15          /* r15 = m */
    movq %rsi, %rbx
    andq $-4, %rbx           /* rbx = m & -4, vector count */

    /* r9 = &C[0][0] */
    movq %rdx, %r9

    /* r14 = n */
    movq %rdi, %r14

    /* i loop counter in r12 */
    xorl %r12d, %r12d        /* i = 0 */

.Lrow_i:
    cmpq %r14, %r12
    jge .Ldone

    /* r8 = &A[i][0] = A + i*m*8 */
    movq %rcx, %r8
    movq %r12, %rax
    imulq %r15, %rax
    shlq $3, %rax
    addq %rax, %r8

    /* j loop */
    xorl %r13d, %r13d        /* j = 0 */
    movq %rcx, %r10          /* r10 = &A[0][0] = A */

.Lcol_j:
    cmpq %r12, %r13
    jg .Lnext_row

    /* compute dot product: sum A[i][k]*A[j][k] */
    vxorpd %ymm2, %ymm2, %ymm2
    xorl %eax, %eax          /* k = 0 */

    /* vector loop if rbx >= 4 */
    cmpq $4, %rbx
    jl .Lscalar_tail

.Lvec_loop:
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd (%r10,%rax,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvec_loop

    /* reduce ymm2 to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

.Lscalar_tail:
    cmpq %r15, %rax
    jge .Lapply_beta

.Lscalar_loop:
    movsd (%r8,%rax,8), %xmm3
    mulsd (%r10,%rax,8), %xmm3
    addsd %xmm3, %xmm2
    incq %rax
    cmpq %r15, %rax
    jl .Lscalar_loop

.Lapply_beta:
    /* C[i][j] = beta * C[i][j] + alpha * d */
    leaq (%r9,%r13,8), %rax
    movsd (%rax), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rax)

    /* advance r10 to next row of A => &A[j+1][0] = r10 + m*8 */
    addq %r15, %r10
    shlq $3, %r10
    subq %r15, %r10
    leaq (%r10,%r15,8), %r10

    incq %r13
    jmp .Lcol_j

.Lnext_row:
    /* advance r9 by n*8 */
    movq %r14, %rax
    shlq $3, %rax
    addq %rax, %r9

    /* increment i */
    incq %r12
    jmp .Lrow_i

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size syrk, .-syrk
