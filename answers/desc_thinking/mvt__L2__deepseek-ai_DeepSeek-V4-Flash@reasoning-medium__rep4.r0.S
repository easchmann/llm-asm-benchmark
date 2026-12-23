/* x86-64 assembly implementation of mvt */
.text
.globl mvt
.type mvt, @function

mvt:
    /* Save callee-saved registers we use */
    pushq %rbx
    pushq %r12
    pushq %r13

    /* stride = n * 8 (bytes per row) */
    mov %rdi, %rax      /* rax = n */
    shl $3, %rax        /* rax = n * 8 */
    mov %rax, %rbx      /* rbx = stride */

    /* rdi still holds n */
    /* rsi = x1, rdx = x2, rcx = y1, r8 = y2, r9 = A */

    /* i = 0, rowptr = A */
    xor %r10, %r10
    mov %r9, %r12       /* rowptr = A */

    /* n_quad = n & ~3 (largest multiple of 4 <= n) */
    mov %rdi, %r13
    and $-4, %r13

outer_loop:
    cmp %rdi, %r10
    jge end_outer

    /* acc_x1 (ymm0) = 0 */
    vxorpd %ymm0, %ymm0, %ymm0

    /* broadcast y2[i] -> ymm5 */
    vmovsd (%r8,%r10,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    /* j = 0 */
    xor %r11, %r11

vector_loop:
    cmp %r13, %r11          /* j < n_quad? */
    jge tail_loop

    /* Load A[row][j..j+3] and y1[j..j+3] */
    vmovupd (%r12,%r11,8), %ymm1
    vmovupd (%rcx,%r11,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0    /* acc_x1 += A*y1 */

    /* Update x2[j..j+3] */
    vmovupd (%rdx,%r11,8), %ymm4
    vmulpd %ymm1, %ymm5, %ymm6    /* A * y2[i] */
    vaddpd %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)  /* store back */

    add $4, %r11
    jmp vector_loop

tail_loop:
    /* scalar remainder */
    vxorpd %xmm7, %xmm7, %xmm7    /* tail accumulator = 0 */

tail_loop_start:
    cmp %rdi, %r11          /* j < n? */
    jge end_inner

    vmovsd (%r12,%r11,8), %xmm1   /* A[row][j] */
    vmovsd (%rcx,%r11,8), %xmm2   /* y1[j] */
    vmulpd %xmm1, %xmm2, %xmm3
    vaddpd %xmm3, %xmm7, %xmm7    /* acc_tail += A*y1 */

    /* Update x2[j] */
    vmovsd (%rdx,%r11,8), %xmm4
    vmulpd %xmm1, %xmm5, %xmm6    /* A * y2[i] */
    vaddpd %xmm6, %xmm4, %xmm4
    vmovsd %xmm4, (%rdx,%r11,8)   /* store */

    inc %r11
    jmp tail_loop_start

end_inner:
    /* Reduce ymm0 to scalar and add tail, then update x1[i] */
    vextractf128 $1, %ymm0, %xmm1 /* high 128 bits */
    vaddpd %xmm1, %xmm0, %xmm0    /* low+high (two doubles) */
    vhaddpd %xmm0, %xmm0, %xmm0   /* horizontal sum */
    vaddsd %xmm7, %xmm0, %xmm0    /* add scalar tail */

    /* x1[i] += sum */
    vaddsd (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%r10,8)

    /* next row */
    add %rbx, %r12          /* rowptr += stride */
    inc %r10                /* i++ */
    jmp outer_loop

end_outer:
    popq %r13
    popq %r12
    popq %rbx
    ret
.size mvt, .-mvt
