.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument (r) from stack before pushing callee-saved regs */
    mov 8(%rsp), %r11

    /* Save callee-saved registers */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* Move arguments to callee-saved registers */
    mov %rdi, %rbx    /* m */
    mov %rsi, %rbp    /* n */
    mov %rdx, %r12    /* A */
    mov %rcx, %r13    /* s */
    mov %r8,  %r14    /* q */
    mov %r9,  %r15    /* p */
    /* r11 already holds r */

    /* Zero-initialize s (vectorized) */
    vxorpd %ymm0, %ymm0, %ymm0
    mov %r13, %rdi            /* rdi = s pointer */
    mov %rbx, %rax            /* rax = m */
    shr $2, %rax
    mov %rax, %r8             /* r8 = vec_count = m/4 */
    mov %rbx, %rax
    and $3, %rax
    mov %rax, %r9             /* r9 = remainder = m%4 */

    test %r8, %r8
    jz 1f
.zero_vec_loop:
    vmovupd %ymm0, (%rdi)
    add $32, %rdi
    dec %r8
    jnz .zero_vec_loop
1:
    test %r9, %r9
    jz .zero_done
.zero_scalar_loop:
    vmovq %xmm0, (%rdi)
    add $8, %rdi
    dec %r9
    jnz .zero_scalar_loop
.zero_done:

    /* Outer loop over rows (i = 0 .. n-1) */
    mov %rbp, %rdi            /* rdi = rows_remaining = n */
    mov %r12, %rcx            /* rcx = current_row_ptr = A */
    xor %rsi, %rsi            /* rsi = i = 0 */

.outer_loop:
    /* Broadcast r[i] */
    vbroadcastsd (%r11, %rsi, 8), %ymm0

    /* Accumulators for q[i] */
    vxorpd %ymm1, %ymm1, %ymm1   /* vector part */
    vxorpd %xmm5, %xmm5, %xmm5   /* scalar remainder part */

    /* Compute vec_count and remainder for this row (m in rbx) */
    mov %rbx, %rax
    shr $2, %rax
    mov %rax, %r8                /* r8 = vec_count */
    mov %rbx, %rax
    and $3, %rax
    mov %rax, %r9                /* r9 = remainder */

    /* Set up inner loop pointers */
    mov %r15, %rdx               /* rdx = p_ptr */
    mov %r13, %r10               /* r10 = s_ptr */
    /* rcx already points to current row of A */

    /* Inner vector loop (j = 0 .. m-1 step 4) */
    test %r8, %r8
    jz .inner_remainder
.inner_vec_loop:
    vmovupd (%rcx), %ymm2        /* load A[i*m + j] */
    vmovupd (%rdx), %ymm3        /* load p[j] */

    /* q_vec += A * p */
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    /* s += A * r[i] */
    vmovupd (%r10), %ymm4        /* load s[j] */
    vmulpd %ymm2, %ymm0, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)        /* store s[j] */

    add $32, %rcx
    add $32, %rdx
    add $32, %r10
    dec %r8
    jnz .inner_vec_loop

.inner_remainder:
    /* Scalar remainder loop */
    test %r9, %r9
    jz .horizontal_sum
.inner_scalar_loop:
    vmovsd (%rcx), %xmm2
    vmovsd (%rdx), %xmm3
    vmovsd (%r10), %xmm4

    /* q_scalar += A * p */
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5

    /* s += A * r[i] */
    vmulsd %xmm0, %xmm2, %xmm2   /* xmm0 has r[i] in low lane */
    vaddsd %xmm2, %xmm4, %xmm4
    vmovsd %xmm4, (%r10)

    add $8, %rcx
    add $8, %rdx
    add $8, %r10
    dec %r9
    jnz .inner_scalar_loop

.horizontal_sum:
    /* Horizontal sum of ymm1 (4 doubles) -> xmm1 */
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %xmm1, %xmm1, %xmm1
    /* Add scalar remainder */
    vaddsd %xmm5, %xmm1, %xmm1
    /* Store q[i] */
    vmovsd %xmm1, (%r14, %rsi, 8)

    /* Advance to next row */
    lea (%rcx, %rbx, 8), %rcx      /* rcx += m*8 */
    inc %rsi
    dec %rdi
    jnz .outer_loop

    /* Restore callee-saved registers and return */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size bicg, .-bicg
