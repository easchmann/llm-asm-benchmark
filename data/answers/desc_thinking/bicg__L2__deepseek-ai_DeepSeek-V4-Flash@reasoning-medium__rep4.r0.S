.text
.globl bicg
.type bicg, @function
bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load arguments into callee-saved registers. */
    movq %rdi, %r10       /* m */
    movq %rsi, %r11       /* n */
    movq %rdx, %r12       /* A */
    movq %rcx, %r13       /* s */
    movq %r8,  %r14       /* q */
    movq %r9,  %r15       /* p */
    movq 16(%rbp), %rbx   /* r (7th argument) */
    movq %rbx, %r8        /* r_ptr = r */
    xorq %rbx, %rbx       /* i = 0 (row index) */

    /* Zero the s vector of length m. */
    xorps %xmm0, %xmm0
    movq %r10, %rax
    testq %rax, %rax
    je   .Lzero_s_done
    movq %r13, %rcx
.Lzero_s:
    movsd %xmm0, (%rcx)
    addq $8, %rcx
    decq %rax
    jne  .Lzero_s
.Lzero_s_done:

    /* Initialize outer loop pointers. */
    movq %r12, %rsi      /* row_ptr = A */
    movq %r14, %rdi      /* q_ptr = q */

.Lrow_loop:
    /* Check i < n */
    cmpq %rbx, %r11
    jle  .Lend

    /* ----- Process one row (i) ----- */
    movq %rsi, %rax      /* A_ptr = row_ptr */
    movq %r15, %rdx      /* p_ptr = p */
    movq %r13, %rcx      /* s_ptr = s */

    movsd (%r8), %xmm8   /* alpha = r[i] */
    vbroadcastsd %xmm8, %ymm1   /* broadcast alpha to all 4 lanes */

    vxorps %xmm2, %xmm2, %xmm2  /* scalar sum for q[i] */

    /* vector_end = m & ~3 */
    movq %r10, %rbp
    andq  $-4, %rbp

    movq $0, %r9         /* j = 0 */

    /* Vector loop: while j < vector_end */
    cmpq %rbp, %r9
    jge  .Lvector_done

    vxorps %ymm0, %ymm0, %ymm0   /* ymm0 = vector accumulator */

.Lvector_loop:
    cmpq %rbp, %r9
    jge  .Lvector_done

    vmovupd (%rax), %ymm3   /* A[i][j..j+3] */
    vmovupd (%rdx), %ymm4   /* p[j..j+3] */

    /* q partial: A * p */
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    /* s update: s[j..j+3] += alpha * A */
    vmulpd %ymm3, %ymm1, %ymm6
    vmovupd (%rcx), %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx)

    /* Advance pointers by 32 bytes (4 doubles). */
    addq $32, %rax
    addq $32, %rdx
    addq $32, %rcx
    addq $4, %r9
    jmp  .Lvector_loop

.Lvector_done:
    /* If any vector iterations were done, reduce ymm0 and add to scalar sum. */
    testq %rbp, %rbp
    jz    .Lvector_reduce_done

    vextractf128 $1, %ymm0, %xmm1    /* xmm1 = upper lane */
    vaddpd     %xmm0, %xmm1, %xmm0   /* xmm0 = [a0+a2, a1+a3] */
    vunpckhpd  %xmm0, %xmm0, %xmm1   /* xmm1 = [a1+a3, ?] */
    vaddsd     %xmm1, %xmm0, %xmm0   /* scalar sum of vector lanes */
    vaddsd     %xmm0, %xmm2, %xmm2   /* add to total sum */

.Lvector_reduce_done:

    /* Scalar loop for leftover elements (j < m). */
.Lscalar_loop:
    cmpq %r10, %r9
    jge  .Lrow_done

    movsd (%rax), %xmm3    /* a = A[i][j] */
    movsd (%rdx), %xmm4    /* p[j] */
    mulsd %xmm4, %xmm3     /* a * p[j] */
    addsd %xmm3, %xmm2     /* sum_scalar += a*p[j] */

    /* s[j] += alpha * a */
    movsd (%rax), %xmm5
    mulsd %xmm8, %xmm5
    movsd (%rcx), %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%rcx)

    addq $8, %rax
    addq $8, %rdx
    addq $8, %rcx
    incq %r9
    jmp  .Lscalar_loop

.Lrow_done:
    /* Store q[i] = scalar sum. */
    movsd %xmm2, (%rdi)

    /* Advance outer loop pointers. */
    movq %r10, %rax
    shlq $3, %rax
    addq %rax, %rsi      /* row_ptr += m * 8 */
    addq $8, %r8         /* r_ptr += 1 */
    addq $8, %rdi        /* q_ptr += 1 */
    incq %rbx            /* i++ */
    jmp  .Lrow_loop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg
