.section .text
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

    /* Load arguments */
    mov %rdi, %r12            /* n */
    /* alpha in %xmm0, beta in %xmm1 */
    mov %rdx, %r14            /* A */
    mov %rcx, %r15            /* B */
    /* tmp in %r8 */
    /* x in %r9 */
    mov 16(%rbp), %r10        /* y (8th argument on stack) */

    /* Broadcast alpha and beta to all lanes of YMM registers */
    vbroadcastsd %xmm0, %ymm6 /* alpha */
    vbroadcastsd %xmm1, %ymm7 /* beta */

    /* Outer loop over i */
    xor %r13, %r13            /* i = 0 */
.outer_loop:
    cmp %r13, %r12
    jge .outer_done

    /* Compute row pointers: A_row = A + i*n, B_row = B + i*n */
    mov %r13, %rax
    imul %r12, %rax           /* rax = i * n */
    shl $3, %rax              /* rax = i * n * 8 (bytes) */
    lea (%r14,%rax), %rsi     /* A_row */
    lea (%r15,%rax), %rdi     /* B_row */

    /* Initialize accumulators */
    vxorpd %ymm4, %ymm4, %ymm4   /* tmp accumulator (vector) */
    vxorpd %ymm5, %ymm5, %ymm5   /* y accumulator (vector) */
    vxorpd %xmm8, %xmm8, %xmm8   /* tmp accumulator (scalar remainder) */
    vxorpd %xmm9, %xmm9, %xmm9   /* y accumulator (scalar remainder) */

    /* Vectorized inner loop (process 4 elements per iteration) */
    mov %r12, %rcx
    sub $4, %rcx              /* rcx = n - 4 */
    cmp $4, %r12
    jl .inner_vec_done        /* skip vector loop if n < 4 */
    xor %r11, %r11            /* j = 0 */
.inner_vec_loop:
    cmp %r11, %rcx
    jg .inner_vec_done

    vmovupd (%rsi,%r11,8), %ymm0   /* load 4 elements of A[i] */
    vmovupd (%rdi,%r11,8), %ymm1   /* load 4 elements of B[i] */
    vmovupd (%r9,%r11,8), %ymm2    /* load 4 elements of x */

    /* Fused multiply-add: accum += A * x, accum += B * x */
    vfmadd231pd %ymm0, %ymm2, %ymm4
    vfmadd231pd %ymm1, %ymm2, %ymm5

    add $4, %r11
    jmp .inner_vec_loop

.inner_vec_done:
    /* Scalar remainder loop */
    cmp %r11, %r12
    jge .inner_done
.inner_scalar_loop:
    cmp %r11, %r12
    jge .inner_done

    movsd (%rsi,%r11,8), %xmm0
    movsd (%rdi,%r11,8), %xmm1
    movsd (%r9,%r11,8), %xmm2
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm1
    addsd %xmm0, %xmm8
    addsd %xmm1, %xmm9

    inc %r11
    jmp .inner_scalar_loop

.inner_done:
    /* Add scalar remainder to vector accumulators (low lane) */
    vaddsd %xmm8, %xmm4, %xmm4
    vaddsd %xmm9, %xmm5, %xmm5

    /* Horizontal sum of vector accumulators */
    vhaddpd %ymm4, %ymm4, %ymm4
    vhaddpd %ymm5, %ymm5, %ymm5
    vextractf128 $1, %ymm4, %xmm10
    vextractf128 $1, %ymm5, %xmm11
    vaddpd %xmm10, %xmm4, %xmm4
    vaddpd %xmm11, %xmm5, %xmm5

    /* Now xmm4 = tmp_i, xmm5 = y_i */
    vmovsd %xmm4, %xmm8          /* save tmp_i */

    /* y_i = alpha * tmp_i + beta * y_i */
    vmulsd %xmm6, %xmm4, %xmm4   /* xmm4 = alpha * tmp_i */
    vmulsd %xmm7, %xmm5, %xmm5   /* xmm5 = beta * y_i */
    vaddsd %xmm4, %xmm5, %xmm5   /* xmm5 = y_i */

    /* Store results */
    vmovsd %xmm8, (%r8,%r13,8)   /* tmp[i] = tmp_i */
    vmovsd %xmm5, (%r10,%r13,8)  /* y[i] = y_i */

    /* Next i */
    inc %r13
    jmp .outer_loop

.outer_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gesummv, .-gesummv
