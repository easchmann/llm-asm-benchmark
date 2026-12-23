/* gesummv implementation in x86-64 AT&T syntax */
.globl gesummv
.type gesummv, @function

gesummv:
    /* Save callee-saved registers we use */
    push %r12
    push %r13
    push %r14
    push %r15

    /* Copy arguments to preserved registers */
    mov %rdi, %r12            /* r12 = n */
    mov %r12, %r13
    shl $3, %r13              /* r13 = n * 8 (row stride in bytes) */
    mov %r12, %r15
    and $-4, %r15             /* r15 = n rounded down to multiple of 4 */
    xor %r14d, %r14d          /* i = 0 */

    mov %rsi, %r10            /* r10 = A row pointer */
    mov %rdx, %r11            /* r11 = B row pointer */
    /* r8 = x, r9 = y (kept as is) */

    /* Save alpha and beta in volatile XMM registers */
    vmovapd %xmm0, %xmm14     /* xmm14 = alpha */
    vmovapd %xmm1, %xmm15     /* xmm15 = beta */

.Lrow_loop:
    cmp %r12, %r14
    jge .Lend                  /* if i >= n, exit */

    /* Zero vector accumulators: ymm0 = sumA, ymm1 = sumB */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    /* j = 0 */
    xor %eax, %eax             /* rax = j */

    /* Vector part: process 4 elements at a time */
.Lvec_loop:
    cmp %r15, %rax
    jge .Lvec_done             /* if j >= n_align, stop */

    /* Load 4 doubles from A, B, and x */
    vmovupd (%r10,%rax,8), %ymm2   /* A[i][j..j+3] */
    vmovupd (%r11,%rax,8), %ymm3   /* B[i][j..j+3] */
    vmovupd (%r8,%rax,8), %ymm4    /* x[j..j+3] */

    /* sumA += A * x */
    vmulpd %ymm2, %ymm4, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    /* sumB += B * x */
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    add $4, %rax
    jmp .Lvec_loop

.Lvec_done:
    /* Reduce ymm0 to scalar sumA in xmm0[0] */
    vextractf128 $1, %ymm0, %xmm2   /* xmm2 = high 128 bits */
    vaddpd %xmm0, %xmm2, %xmm0      /* xmm0 = [a0+a2, a1+a3] */
    vshufpd $0x1, %xmm0, %xmm0, %xmm2 /* xmm2 = [a1+a3, a0+a2] */
    vaddsd %xmm0, %xmm2, %xmm0      /* xmm0[0] = sumA */

    /* Reduce ymm1 to scalar sumB in xmm1[0] */
    vextractf128 $1, %ymm1, %xmm3   /* xmm3 = high 128 bits */
    vaddpd %xmm1, %xmm3, %xmm1      /* xmm1 = [b0+b2, b1+b3] */
    vshufpd $0x1, %xmm1, %xmm1, %xmm3 /* xmm3 = [b1+b3, b0+b2] */
    vaddsd %xmm1, %xmm3, %xmm1      /* xmm1[0] = sumB */

    /* Scalar part for remaining elements (j = rax .. n-1) */
.Lscalar_loop:
    cmp %r12, %rax
    jge .Lscalar_done

    /* Load scalar A[i][j], B[i][j], x[j] */
    vmovsd (%r10,%rax,8), %xmm2
    vmovsd (%r11,%rax,8), %xmm3
    vmovsd (%r8,%rax,8), %xmm4

    vmulpd? Actually scalar multiply:
    vmulsd %xmm2, %xmm4, %xmm2    /* A * x */
    vmulsd %xmm3, %xmm4, %xmm3    /* B * x */
    vaddsd %xmm2, %xmm0, %xmm0    /* sumA += A*x */
    vaddsd %xmm3, %xmm1, %xmm1    /* sumB += B*x */

    inc %rax
    jmp .Lscalar_loop

.Lscalar_done:
    /* Compute y[i] = alpha*sumA + beta*sumB */
    vmulsd %xmm14, %xmm0, %xmm2   /* alpha * sumA */
    vmulsd %xmm15, %xmm1, %xmm3   /* beta * sumB */
    vaddsd %xmm2, %xmm3, %xmm2    /* sum */
    vmovsd %xmm2, (%r9,%r14,8)    /* y[i] = sum */

    /* Move to next row */
    add %r13, %r10                /* A += n*8 */
    add %r13, %r11                /* B += n*8 */
    inc %r14                      /* i++ */
    jmp .Lrow_loop

.Lend:
    /* Restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
.size gesummv, .-gesummv
