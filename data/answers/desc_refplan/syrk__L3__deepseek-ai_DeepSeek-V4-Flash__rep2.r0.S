.section .text
.globl syrk
.type syrk, @function

syrk:
    pushq %rbx
    vzeroupper

    /* rdi = n, rsi = m, rdx = C, rcx = A */
    /* xmm0 = alpha, xmm1 = beta */

    /* Save m & -4 as vector length in rbx */
    movq %rsi, %rbx
    andq $-4, %rbx

    /* r9 = pointer to C row i (current row) */
    movq %rdx, %r9

    /* outer loop over i */
    xorl %edx, %edx           /* i = 0 */

.Lrow_i:
    cmpq %rdi, %rdx
    jge .Ldone

    /* r8 = &A[i][0] */
    movq %rcx, %r8            /* base A */
    imulq %rsi, %rdx
    shlq $3, %rdx
    addq %rdx, %r8
    movq %rdx, %rax           /* keep for restoring rdx as i*8*m? better: */
    movq %rdi, %r11           /* temp? we’ll keep i counter in rdx properly */   

    /* undo rdx multiplication: keep i in a saver */
    movq %rdx, %r13           /* r13 = i*8*m */
    movq %rdi, %r14           /* r14 = n */
    movq %rsi, %r15           /* r15 = m */

    /* j loop */
    xorl %r11d, %r11d         /* j = 0 */
    movq %rcx, %r10           /* r10 = &A[0][0] = A */

.Lcol_j:
    cmpq %rdx, %r11
    jg .Lnext_row            /* if j > i, done with this row */

    /* compute dot product: sum A[i][k]*A[j][k] */
    vxorpd %ymm2, %ymm2, %ymm2
    xorl %eax, %eax           /* k = 0 */

    /* vector loop if rbx >= 4 */
    cmpq $4, %rbx
    jl .Lscalar_tail

.Lvec_loop:
    /* load 4 doubles from A[i] and A[j] */
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd (%r10,%rax,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvec_loop

    /* reduce ymm2 to one scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2    /* now xmm2[0] has the sum */

.Lscalar_tail:
    cmpq %rsi, %rax
    jge .Lapply_beta

.Lscalar_loop:
    movsd (%r8,%rax,8), %xmm3
    mulsd (%r10,%rax,8), %xmm3
    addsd %xmm3, %xmm2
    incq %rax
    cmpq %rsi, %rax
    jl .Lscalar_loop

.Lapply_beta:
    /* C[i][j] = beta * C[i][j] + alpha * d */
    leaq (%r9,%r11,8), %rbx       /* rbx = &C[i][j] */
    movsd (%rbx), %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rbx)

    /* advance r10 to next row of A */
    addq %r15, %r10
    addq $8, %r10
    subq %r15, %r10
    leaq (%r10,%r15,8), %r10

    incq %r11
    jmp .Lcol_j

.Lnext_row:
    /* r9 += n*8 */
    movq %r14, %rax
    shlq $3, %rax
    addq %rax, %r9

    /* r8 += m*8 already? */ 
    /* i++ */
    incq %rdx
    jmp .Lrow_i

.Ldone:
    vzeroupper
    popq %rbx
    ret
.size syrk, .-syrk
