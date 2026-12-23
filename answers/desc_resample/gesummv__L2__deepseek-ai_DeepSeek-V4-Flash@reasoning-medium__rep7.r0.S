/* gesummv: y = alpha*A*x + beta*B*x */
    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* save alpha, beta on stack */
    sub $32, %rsp
    movsd %xmm0, 0(%rsp)      /* alpha */
    movsd %xmm1, 8(%rsp)      /* beta */

    /* copy arguments to callee-saved integer registers */
    mov %rdi, %r12            /* n */
    mov %rdx, %r13            /* A */
    mov %rcx, %r14            /* B */
    mov %r9, %rbx             /* x */
    mov 16(%rbp), %r15        /* y */

    mov %r12, %r11            /* row counter = n */
    test %r11, %r11
    jz .Lend

.Lrow:
    /* obtain accA = 0, accB = 0 */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    /* vectorized column loop: n / 4 */
    mov %r12, %rax
    shr $2, %rax
    mov %rax, %r10
    xor %edx, %edx            /* column index */

    test %r10, %r10
    jz .Lvec_done

.Lvec_loop:
    vmovupd (%r13,%rdx,8), %ymm2   /* A[i][j..j+3] */
    vmovupd (%r14,%rdx,8), %ymm3   /* B[i][j..j+3] */
    vmovupd (%rbx,%rdx,8), %ymm4   /* x[j..j+3] */

    vmulpd %ymm2, %ymm4, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0     /* accA += A*x */

    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1     /* accB += B*x */

    add $4, %rdx
    dec %r10
    jnz .Lvec_loop

.Lvec_done:
    /* horizontal reduction of ymm0 -> xmm0 (sumA) */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    /* horizontal reduction of ymm1 -> xmm1 (sumB) */
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1

    /* tail: remaining 0..3 elements */
    mov %rdx, %rax
.Ltail:
    cmp %r12, %rax
    jge .Lrow_done

    movsd (%r13,%rax,8), %xmm2
    mulsd (%rbx,%rax,8), %xmm2
    addsd %xmm2, %xmm0

    movsd (%r14,%rax,8), %xmm3
    mulsd (%rbx,%rax,8), %xmm3
    addsd %xmm3, %xmm1

    inc %rax
    jmp .Ltail

.Lrow_done:
    /* y[i] = alpha*sumA + beta*sumB */
    movsd 0(%rsp), %xmm2     /* alpha */
    mulsd %xmm2, %xmm0
    movsd 8(%rsp), %xmm3     /* beta */
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r15)

    /* advance to next row */
    lea (%r13,%r12,8), %r13
    lea (%r14,%r12,8), %r14
    add $8, %r15

    dec %r11
    jnz .Lrow

.Lend:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gesummv, .-gesummv
