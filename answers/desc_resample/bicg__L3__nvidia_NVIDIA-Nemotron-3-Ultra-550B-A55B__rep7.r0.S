.section .text
.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument (r) from stack */
    mov 8(%rsp), %rax

    /* Save callee-saved registers */
    push %r12
    push %r13
    push %r14
    push %r15

    /* Move arguments to stable registers */
    mov %rdi, %r10      /* m */
    mov %rsi, %r11      /* n */
    mov %rdx, %r12      /* A */
    mov %rcx, %r13      /* s */
    mov %r8,  %r14      /* q */
    mov %r9,  %r15      /* p */
    /* %rax already holds r */

    /* ------------------------------------------------------------
     * Zero the output vector s (length m)
     * ----------------------------------------------------------*/
    mov %r13, %rsi              /* s pointer */
    vxorpd %ymm0, %ymm0, %ymm0  /* zero vector */
    mov %r10, %rcx
    shr $2, %rcx                /* rcx = m / 4 */
    test %rcx, %rcx
    jz .zero_rem
.zero_loop:
    vmovupd %ymm0, (%rsi)
    add $32, %rsi
    dec %rcx
    jnz .zero_loop
.zero_rem:
    mov %r10, %rcx
    and $3, %rcx                /* rcx = m % 4 */
    jz .zero_done
    vxorpd %xmm0, %xmm0, %xmm0
.rem_zero_loop:
    vmovsd %xmm0, (%rsi)
    add $8, %rsi
    dec %rcx
    jnz .rem_zero_loop
.zero_done:

    /* ------------------------------------------------------------
     * Compute s = A^T * r
     *   for i = 0..n-1:
     *       s += r[i] * A[i,:]
     * ----------------------------------------------------------*/
    mov %r12, %rsi          /* row_ptr = A */
    xor %rdi, %rdi          /* i = 0 */
.outer_s:
    mov %r13, %rdx          /* s_ptr = s */
    vmovsd (%rax, %rdi, 8), %xmm1   /* load r[i] */
    vbroadcastsd %xmm1, %ymm1       /* broadcast to 4 lanes */

    mov %r10, %rcx
    shr $2, %rcx            /* rcx = m / 4 */
    test %rcx, %rcx
    jz .rem_s
.inner_s:
    vmovupd (%rsi), %ymm2           /* load 4 elements of A */
    vmovupd (%rdx), %ymm3           /* load 4 elements of s */
    vmulpd %ymm1, %ymm2, %ymm2      /* ymm2 = r[i] * A */
    vaddpd %ymm3, %ymm2, %ymm3      /* ymm3 = s + ymm2 */
    vmovupd %ymm3, (%rdx)           /* store back to s */
    add $32, %rsi
    add $32, %rdx
    dec %rcx
    jnz .inner_s
.rem_s:
    mov %r10, %rcx
    and $3, %rcx            /* rcx = m % 4 */
    jz .next_i_s
.rem_loop_s:
    vmovsd (%rsi), %xmm2
    vmovsd (%rdx), %xmm3
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .rem_loop_s
.next_i_s:
    inc %rdi
    cmp %r11, %rdi
    jl .outer_s

    /* ------------------------------------------------------------
     * Compute q = A * p
     *   for i = 0..n-1:
     *       q[i] = sum_j A[i,j] * p[j]
     * ----------------------------------------------------------*/
    mov %r12, %rsi          /* reset row_ptr to A */
    xor %rdi, %rdi          /* i = 0 */
.outer_q:
    vxorpd %ymm0, %ymm0, %ymm0   /* vector accumulator = 0 */
    vxorpd %xmm3, %xmm3, %xmm3   /* scalar remainder accumulator = 0 */
    mov %r15, %rdx        /* p_ptr = p */

    mov %r10, %rcx
    shr $2, %rcx            /* rcx = m / 4 */
    test %rcx, %rcx
    jz .rem_q
.inner_q:
    vmovupd (%rsi), %ymm1           /* load 4 elements of A */
    vmovupd (%rdx), %ymm2           /* load 4 elements of p */
    vmulpd %ymm1, %ymm2, %ymm1      /* ymm1 = A * p */
    vaddpd %ymm1, %ymm0, %ymm0      /* accumulate */
    add $32, %rsi
    add $32, %rdx
    dec %rcx
    jnz .inner_q
.rem_q:
    mov %r10, %rcx
    and $3, %rcx            /* rcx = m % 4 */
    jz .hsum_q
.rem_loop_q:
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .rem_loop_q
.hsum_q:
    /* Horizontal sum of ymm0 (4 partial sums) */
    vextractf128 $1, %ymm0, %xmm4   /* high 128 bits */
    vaddpd %xmm4, %xmm0, %xmm0      /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add */
    vaddsd %xmm3, %xmm0, %xmm0      /* add scalar remainder */
    vmovsd %xmm0, (%r14, %rdi, 8)   /* store q[i] */

    inc %rdi
    cmp %r11, %rdi
    jl .outer_q

    /* Restore callee-saved registers and return */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size bicg, .-bicg
