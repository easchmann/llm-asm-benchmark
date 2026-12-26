.section .text
.global gesummv
.type gesummv, @function

gesummv:
    /* System V AMD64 calling convention:
     * rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = B, r9 = tmp
     * [rsp+8] = x, [rsp+16] = y
     */
    pushq %rbp
    movq %rsp, %rbp

    /* Save callee-saved registers that we will use */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15       /* r15 = n */
    movq %rcx, %r12       /* r12 = A */
    movq %r8,  %r13       /* r13 = B */
    movq %r9,  %r14       /* r14 = tmp */
    movq 16(%rbp), %r10   /* r10 = x */
    movq 24(%rbp), %r11   /* r11 = y */

    /* Load alpha and beta into XMM registers and broadcast to YMM */
    vmovsd %xmm1, %xmm2           /* xmm2 = alpha */
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = [alpha, alpha, alpha, alpha] */
    vmovsd %xmm3, %xmm3           /* xmm3 = beta (already in xmm3 per convention? No, rdx is beta) */
    /* Correction: rdx holds beta (integer register). Move to xmm. */
    vmovq %rdx, %xmm3
    vbroadcastsd %xmm3, %ymm3     /* ymm3 = [beta, beta, beta, beta] */

    /* Initialize loop index i = 0 */
    xorq %rax, %rax

.outer_loop:
    cmpq %r15, %rax
    jge .done

    /* Pointers for current row i */
    /* A_row = A + i * n * 8 */
    /* B_row = B + i * n * 8 */
    leaq (%r12,%rax,8), %rdi      /* rdi = A + i*8 (temp) */
    imulq %r15, %rdi              /* rdi = (A + i*8) * n? No. */
    /* Better: offset = i * n */
    movq %rax, %rcx
    imulq %r15, %rcx              /* rcx = i * n */
    leaq (%r12,%rcx,8), %rdi      /* rdi = A_row */
    leaq (%r13,%rcx,8), %rsi      /* rsi = B_row */
    /* x pointer */
    movq %r10, %rdx               /* rdx = x */

    /* Accumulators */
    vxorpd %ymm0, %ymm0, %ymm0    /* ymm0 = sum_A (tmp[i]) */
    vxorpd %ymm1, %ymm1, %ymm1    /* ymm1 = sum_B (y[i]) */

    /* Inner loop index j = 0 */
    xorq %rcx, %rcx

.inner_loop:
    cmpq %r15, %rcx
    jge .inner_done

    /* Check if we can do a vector iteration (4 doubles) */
    leaq 4(%rcx), %rbx
    cmpq %r15, %rbx
    jg .scalar_inner

    /* Vectorized load: 4 doubles from A_row, B_row, x */
    vmovupd (%rdi,%rcx,8), %ymm4      /* ymm4 = A[i, j..j+3] */
    vmovupd (%rsi,%rcx,8), %ymm5      /* ymm5 = B[i, j..j+3] */
    vmovupd (%rdx,%rcx,8), %ymm6      /* ymm6 = x[j..j+3] */

    /* FMA: sum_A += A * x; sum_B += B * x */
    vfmadd231pd %ymm6, %ymm4, %ymm0
    vfmadd231pd %ymm6, %ymm5, %ymm1

    addq $4, %rcx
    jmp .inner_loop

.scalar_inner:
    /* Scalar cleanup for remaining 1-3 elements */
    vmovsd (%rdi,%rcx,8), %xmm4
    vmovsd (%rsi,%rcx,8), %xmm5
    vmovsd (%rdx,%rcx,8), %xmm6
    vfmadd231sd %xmm6, %xmm4, %xmm0
    vfmadd231sd %xmm6, %xmm5, %xmm1
    incq %rcx
    cmpq %r15, %rcx
    jl .scalar_inner

.inner_done:
    /* Horizontal sum of ymm0 and ymm1 (4 elements each) */
    /* sum_A */
    vextractf128 $1, %ymm0, %xmm4     /* xmm4 = high 128 bits of sum_A */
    vaddpd %xmm4, %xmm0, %xmm0        /* xmm0 = low + high */
    vhaddpd %xmm0, %xmm0, %xmm0       /* xmm0 = [sum0+sum1, sum2+sum3] */
    vhaddpd %xmm0, %xmm0, %xmm0       /* xmm0 = [total_sum, total_sum] */
    /* sum_B */
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    /* Store tmp[i] = sum_A */
    vmovsd %xmm0, (%r14,%rax,8)

    /* Compute y[i] = alpha * sum_A + beta * sum_B */
    vmulsd %xmm2, %xmm0, %xmm0        /* xmm0 = alpha * sum_A */
    vmulsd %xmm3, %xmm1, %xmm1        /* xmm1 = beta * sum_B */
    vaddsd %xmm1, %xmm0, %xmm0        /* xmm0 = alpha*sum_A + beta*sum_B */

    /* Store y[i] */
    vmovsd %xmm0, (%r11,%rax,8)

    /* Next i */
    incq %rax
    jmp .outer_loop

.done:
    /* Restore registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv
