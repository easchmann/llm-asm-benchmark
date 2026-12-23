.globl bicg
.type bicg, @function
bicg:
    /* 
     * System V AMD64 calling convention:
     * rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
     * 7th arg (r) at 8(%rsp) on entry
     * Callee-saved: rbx, rbp, r12-r15
     */
    
    /* Save callee-saved registers first */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* Now load 7th argument (r) from stack - it's at 8(%rsp) + 6*8 = 56(%rsp) */
    mov 56(%rsp), %r11        /* r = 7th argument */

    /* Move arguments to callee-saved registers */
    mov %rdi, %rbx            /* rbx = m */
    mov %rsi, %rbp            /* rbp = n */
    mov %rdx, %r12            /* r12 = A */
    mov %rcx, %r13            /* r13 = s */
    mov %r8,  %r14            /* r14 = q */
    mov %r9,  %r15            /* r15 = p */
    /* r11 = r */

    /* Zero-initialize s[0..m-1] */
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

    /* Outer loop over rows i = 0 .. n-1 */
    mov %rbp, %rdi            /* rdi = rows_remaining = n */
    mov %r12, %rcx            /* rcx = current_row_ptr = A */
    xor %rsi, %rsi            /* rsi = i = 0 */

.outer_loop:
    /* Broadcast r[i] to all lanes of ymm0 */
    vbroadcastsd (%r11, %rsi, 8), %ymm0

    /* Accumulators for q[i] */
    vxorpd %ymm1, %ymm1, %ymm1   /* vector accumulator (4 doubles) */
    vxorpd %xmm5, %xmm5, %xmm5   /* scalar remainder accumulator */

    /* Compute loop counts for this row */
    mov %rbx, %rax
    shr $2, %rax
    mov %rax, %r8                /* r8 = vec_count = m/4 */
    mov %rbx, %rax
    and $3, %rax
    mov %rax, %r9                /* r9 = remainder = m%4 */

    /* Set up inner loop pointers */
    mov %r15, %rdx               /* rdx = p pointer */
    mov %r13, %r10               /* r10 = s pointer */
    /* rcx = current row of A */

    /* Inner vector loop: process 4 elements at a time */
    test %r8, %r8
    jz .inner_remainder
.inner_vec_loop:
    vmovupd (%rcx), %ymm2        /* load A[i*m + j .. j+3] */
    vmovupd (%rdx), %ymm3        /* load p[j .. j+3] */

    /* q_vec += A * p */
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    /* s[j..j+3] += A[i*m+j..j+3] * r[i] */
    vmovupd (%r10), %ymm4        /* load s[j..j+3] */
    vmulpd %ymm2, %ymm0, %ymm5   /* A * r[i] */
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)        /* store s[j..j+3] */

    add $32, %rcx                /* advance A pointer by 4 doubles */
    add $32, %rdx                /* advance p pointer by 4 doubles */
    add $32, %r10                /* advance s pointer by 4 doubles */
    dec %r8
    jnz .inner_vec_loop

.inner_remainder:
    /* Scalar remainder loop */
    test %r9, %r9
    jz .horizontal_sum
.inner_scalar_loop:
    vmovsd (%rcx), %xmm2         /* load A[i*m + j] */
    vmovsd (%rdx), %xmm3         /* load p[j] */
    vmovsd (%r10), %xmm4         /* load s[j] */

    /* q_scalar += A * p */
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5

    /* s[j] += A[i*m+j] * r[i] */
    vmulsd %xmm0, %xmm2, %xmm2   /* xmm0 has r[i] in low lane */
    vaddsd %xmm2, %xmm4, %xmm4
    vmovsd %xmm4, (%r10)         /* store s[j] */

    add $8, %rcx
    add $8, %rdx
    add $8, %r10
    dec %r9
    jnz .inner_scalar_loop

.horizontal_sum:
    /* Horizontal sum of ymm1 (4 doubles) -> xmm1 */
    vhaddpd %ymm1, %ymm1, %ymm1  /* ymm1[0]+=ymm1[1], ymm1[2]+=ymm1[3] */
    vextractf128 $1, %ymm1, %xmm2 /* extract high 128 bits */
    vaddsd %xmm2, %xmm1, %xmm1   /* add high to low */
    /* Add scalar remainder */
    vaddsd %xmm5, %xmm1, %xmm1
    /* Store q[i] */
    vmovsd %xmm1, (%r14, %rsi, 8)

    /* Advance to next row: rcx += m * 8 */
    lea (%rcx, %rbx, 8), %rcx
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
