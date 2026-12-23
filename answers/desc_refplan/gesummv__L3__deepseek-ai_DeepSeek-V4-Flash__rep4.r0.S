.globl gesummv
gesummv:
    pushq %rbp
    movq %rsp, %rbp

    /* rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y */
    /* xmm0 = alpha, xmm1 = beta */

    /* Compute rax = n & -4 (vector count) */
    movq %rdi, %rax
    andq $-4, %rax

    /* r10 = row index i = 0 */
    xorl %r10d, %r10d

    /* Compute the row stride in bytes: 8*n */
    leaq (%rdi,%rdi,8), %r11   /* r11 = n * 8 */
    /* We'll need r11 for pointer increments later, but we also use r11 for j, so store stride in rbp-8 */

    /* Save the stride in a callee-saved-ish way - use rbp-8 */
    subq $16, %rsp
    movq %r11, -8(%rbp)

    /* Outer loop over rows */
.row_loop:
    cmpq %rdi, %r10
    jge .done_rows

    /* Clear accumulators ymm2, ymm3 */
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    /* Vector loop j = 0 to rax */
    xorl %r11d, %r11d
    cmpq %rax, %r11
    jge .vector_done

.vector_loop:
    /* Load x[j..j+3] into ymm4 */
    vmovupd (%r8, %r11, 8), %ymm4

    /* A row contribution: tmp = A_row[j..j+3] * x */
    vmovupd (%rsi, %r11, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    /* B row contribution */
    vmovupd (%rdx, %r11, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addq $4, %r11
    cmpq %rax, %r11
    jl .vector_loop

.vector_done:
    /* Reduce ymm2 (A-sum) */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2

    /* Reduce ymm3 (B-sum) */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3

    /* Scalar tail loop j = rax to n */
    cmpq %rdi, %rax
    jge .scalar_done

.scalar_loop:
    /* A[i][j] * x[j] */
    vmovsd (%rsi, %rax, 8), %xmm4
    vmulsd (%r8, %rax, 8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    /* B[i][j] * x[j] */
    vmovsd (%rdx, %rax, 8), %xmm4
    vmulsd (%r8, %rax, 8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3

    incq %rax
    cmpq %rdi, %rax
    jl .scalar_loop

.scalar_done:
    /* Store tmp[i] = A-sum */
    vmovsd %xmm2, (%rcx, %r10, 8)

    /* y[i] = alpha * A-sum + beta * B-sum */
    vmulsd %xmm0, %xmm2, %xmm2
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r9, %r10, 8)

    /* Advance row pointers by stride */
    movq -8(%rbp), %r11
    addq %r11, %rsi   /* A += stride */
    addq %r11, %rdx   /* B += stride */

    /* i++ */
    incq %r10

    /* Reset rax = n & -4 for next row (and scalar loop count) */
    movq %rdi, %rax
    andq $-4, %rax

    jmp .row_loop

.done_rows:
    vzeroupper
    movq %rbp, %rsp
    popq %rbp
    ret
