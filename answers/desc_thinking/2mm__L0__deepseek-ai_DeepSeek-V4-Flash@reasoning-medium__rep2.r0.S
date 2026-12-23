/* mm2: void mm2(long ni, long nj, long nk, long nl,
                double alpha, double beta,
                double *tmp, const double *A, const double *B,
                const double *C, double *D) */
.text
.globl mm2
.type mm2, @function
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* load integer arguments */
    movq %rdi, %r12          /* ni */
    movq %rsi, %r13          /* nj */
    movq %rdx, %r14          /* nk */
    movq %rcx, %r15          /* nl */

    /* load pointers */
    movq 8(%rbp), %rbx       /* tmp */
    movq 16(%rbp), %r8       /* A */
    movq 24(%rbp), %r9       /* B */
    /* C and D are loaded later after first phase */

    /* load scalar constants */
    vmovapd %xmm0, %xmm2     /* alpha */
    vmovapd %xmm1, %xmm3     /* beta */

    /* ------------------------------------------------------------------
     * First phase: compute tmp[i*nj + j] =
     *              alpha * sum_k A[i*nk + k] * B[k*nj + j]
     * ------------------------------------------------------------------ */
    xorq %rax, %rax          /* i = 0 */
.L1_outer:
    cmpq %r12, %rax
    jge .L1_end

    /* rdi = &tmp[i][0] = tmp + i*nj */
    movq %r13, %rsi
    imulq %rax, %rsi
    leaq (%rbx,%rsi,8), %rdi

    /* zero out the tmp row */
    xorq %rcx, %rcx          /* j = 0 */
.L1_init:
    cmpq %r13, %rcx
    jge .L1_init_done
    leaq 4(%rcx), %rdx
    cmpq %rdx, %r13
    jl .L1_init_tail         /* fewer than 4 remaining */
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp .L1_init
.L1_init_tail:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp .L1_init
.L1_init_done:

    /* k loop */
    xorq %rdx, %rdx          /* k = 0 */
.L1_k_loop:
    cmpq %r14, %rdx
    jge .L1_k_done

    /* a = alpha * A[i*nk + k] */
    movq %r14, %rsi
    imulq %rax, %rsi
    addq %rdx, %rsi
    movsd (%r8,%rsi,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm4    /* ymm4 = {a,a,a,a} */

    /* rsi = &B[k][0] = B + k*nj */
    movq %r13, %rsi
    imulq %rdx, %rsi
    leaq (%r9,%rsi,8), %rsi

    /* j loop */
    xorq %rcx, %rcx          /* j = 0 */
.L1_j_loop:
    cmpq %r13, %rcx
    jge .L1_j_done
    leaq 4(%rcx), %r10
    cmpq %r10, %r13
    jl .L1_j_tail

    /* vector 4 elements */
    vmovupd (%rsi,%rcx,8), %ymm5   /* B_vec */
    vmovupd (%rdi,%rcx,8), %ymm6   /* tmp_vec */
    vmulpd %ymm4, %ymm5, %ymm5     /* product = a * B_vec */
    vaddpd %ymm5, %ymm6, %ymm6     /* tmp_vec += product */
    vmovupd %ymm6, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp .L1_j_loop

.L1_j_tail:
    /* scalar remainder */
    movsd (%rsi,%rcx,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    addsd (%rdi,%rcx,8), %xmm5
    movsd %xmm5, (%rdi,%rcx,8)
    incq %rcx
    jmp .L1_j_loop
.L1_j_done:

    incq %rdx
    jmp .L1_k_loop
.L1_k_done:

    incq %rax
    jmp .L1_outer
.L1_end:

    /* load C and D pointers for second phase */
    movq 32(%rbp), %r10      /* C */
    movq 40(%rbp), %r11      /* D */

    /* ------------------------------------------------------------------
     * Second phase: D[i*nl + j] = beta * D[i*nl + j] +
     *               sum_k tmp[i*nj + k] * C[k*nl + j]
     * ------------------------------------------------------------------ */
    xorq %rax, %rax          /* i = 0 */
.L2_outer:
    cmpq %r12, %rax
    jge .L2_end

    /* rdi = &D[i][0] = D + i*nl */
    movq %r15, %rsi
    imulq %rax, %rsi
    leaq (%r11,%rsi,8), %rdi

    /* scale the whole D row by beta */
    xorq %rcx, %rcx          /* j = 0 */
.L2_scale:
    cmpq %r15, %rcx
    jge .L2_scale_done
    leaq 4(%rcx), %rdx
    cmpq %rdx, %r15
    jl .L2_scale_tail
    vmovupd (%rdi,%rcx,8), %ymm0
    vbroadcastsd %xmm3, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp .L2_scale
.L2_scale_tail:
    movsd (%rdi,%rcx,8), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp .L2_scale
.L2_scale_done:

    /* k loop over nj */
    xorq %rdx, %rdx          /* k = 0 */
.L2_k_loop:
    cmpq %r13, %rdx
    jge .L2_k_done

    /* t = tmp[i*nj + k] */
    movq %r13, %rsi
    imulq %rax, %rsi
    addq %rdx, %rsi
    movsd (%rbx,%rsi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4    /* ymm4 = {t,t,t,t} */

    /* rsi = &C[k][0] = C + k*nl */
    movq %r15, %rsi
    imulq %rdx, %rsi
    leaq (%r10,%rsi,8), %rsi

    /* j loop */
    xorq %rcx, %rcx          /* j = 0 */
.L2_j_loop:
    cmpq %r15, %rcx
    jge .L2_j_done
    leaq 4(%rcx), %r8
    cmpq %r8, %r15
    jl .L2_j_tail

    /* vector 4 elements */
    vmovupd (%rdi,%rcx,8), %ymm0   /* D_vec */
    vmovupd (%rsi,%rcx,8), %ymm1   /* C_vec */
    vmulpd %ymm4, %ymm1, %ymm1     /* product = t * C_vec */
    vaddpd %ymm1, %ymm0, %ymm0     /* D_vec += product */
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp .L2_j_loop

.L2_j_tail:
    /* scalar remainder */
    movsd (%rsi,%rcx,8), %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    addsd (%rdi,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp .L2_j_loop
.L2_j_done:

    incq %rdx
    jmp .L2_k_loop
.L2_k_done:

    incq %rax
    jmp .L2_outer
.L2_end:

    /* epilogue */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
