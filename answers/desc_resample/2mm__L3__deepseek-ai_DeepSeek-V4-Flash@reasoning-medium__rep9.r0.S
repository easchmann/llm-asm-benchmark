/* mm2: D = alpha * (A * B) * C + beta * D
   All matrices are row-major, handled with runtime sizes.
   void mm2(long ni, long nj, long nk, long nl,
            double alpha, double beta,
            double *tmp, const double *A, const double *B,
            const double *C, double *D)
*/

    .text
    .globl mm2
    .type mm2, @function
mm2:
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $48, %rsp          /* local space: 0=alpha, 8=beta, 16=A, 24=B, 32=C, 40=D */

    /* Save arguments in local stack */
    movsd %xmm0, 0(%rsp)    /* alpha */
    movsd %xmm1, 8(%rsp)    /* beta  */
    movq %r9, 16(%rsp)      /* A     */
    movq 16(%rbp), %rax
    movq %rax, 24(%rsp)     /* B     */
    movq 24(%rbp), %rax
    movq %rax, 32(%rsp)     /* C     */
    movq 32(%rbp), %rax
    movq %rax, 40(%rsp)     /* D     */

    /* Now registers:
       r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = tmp
    */
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %r15
    movq %r8, %rbx          /* tmp pointer */

    /* ============ Step 1: tmp = alpha * A * B ============ */
    xorl %r8d, %r8d         /* i = 0 */
.L_i1_loop:
    cmpq %r12, %r8
    jge .L_i1_done

    /* tmp_row_base = tmp + i * nj * 8 */
    movq %r8, %rax
    imulq %r13, %rax        /* i*nj */
    shlq $3, %rax
    addq %rbx, %rax
    movq %rax, %r11          /* r11 = tmp_row_base */

    /* zero the entire row of tmp */
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %r9d, %r9d         /* j = 0 */
.L_zero_row:
    cmpq %r13, %r9
    jge .L_zero_done
    movq %r13, %rax
    subq %r9, %rax          /* remaining */
    cmpq $4, %rax
    jl  .L_zero_scalar
    vmovupd %ymm0, (%r11,%r9,8)
    addq $4, %r9
    jmp .L_zero_row
.L_zero_scalar:
    movsd %xmm0, (%r11,%r9,8)
    incq %r9
    jmp .L_zero_row
.L_zero_done:

    /* k loop */
    xorl %r10d, %r10d       /* k = 0 */
.L_k1_loop:
    cmpq %r14, %r10
    jge .L_k1_done

    /* a = alpha * A[i][k] */
    movq %r8, %rax
    imulq %r14, %rax
    addq %r10, %rax         /* i*nk + k */
    movq 16(%rsp), %rdi     /* A */
    vmovsd (%rdi,%rax,8), %xmm1
    vmulsd 0(%rsp), %xmm1, %xmm1   /* alpha * A[i][k] */
    vbroadcastsd %xmm1, %ymm1      /* broadcast to ymm1 */

    /* j loop: accumulate tmp[i][j] += a * B[k][j] */
    xorl %r9d, %r9d         /* j = 0 */
.L_j1_loop:
    cmpq %r13, %r9
    jge .L_j1_done

    movq %r13, %rax
    subq %r9, %rax
    cmpq $4, %rax
    jl  .L_j1_scalar

    /* vector case: 4 doubles */
    movq 24(%rsp), %rsi     /* B */
    movq %r10, %rax
    imulq %r13, %rax        /* k*nj */
    addq %r9, %rax          /* k*nj + j */
    vmovupd (%rsi,%rax,8), %ymm2   /* B[k][j..j+3] */

    vmovupd (%r11,%r9,8), %ymm3    /* tmp[i][j..j+3] */
    vmulpd %ymm2, %ymm1, %ymm4     /* a*B */
    vaddpd %ymm4, %ymm3, %ymm3     /* tmp += a*B */
    vmovupd %ymm3, (%r11,%r9,8)

    addq $4, %r9
    jmp .L_j1_loop

.L_j1_scalar:
    /* scalar remainder */
.L_j1_scalar_loop:
    cmpq %r13, %r9
    jge .L_j1_done
    movq 24(%rsp), %rsi     /* B */
    movq %r10, %rax
    imulq %r13, %rax
    addq %r9, %rax
    vmovsd (%rsi,%rax,8), %xmm2    /* B[k][j] */
    vmovsd (%r11,%r9,8), %xmm3     /* tmp[i][j] */
    vmulsd %xmm2, %xmm1, %xmm2     /* a*B */
    vaddsd %xmm3, %xmm2, %xmm3
    vmovsd %xmm3, (%r11,%r9,8)
    incq %r9
    jmp .L_j1_scalar_loop

.L_j1_done:
    incq %r10               /* k++ */
    jmp .L_k1_loop

.L_k1_done:
    incq %r8                /* i++ */
    jmp .L_i1_loop
.L_i1_done:

    /* ============ Step 2: D = tmp * C + beta * D ============ */
    xorl %r8d, %r8d         /* i = 0 */
.L_i2_loop:
    cmpq %r12, %r8
    jge .L_i2_done

    /* D_row_base = D + i*nl*8 */
    movq %r8, %rax
    imulq %r15, %rax        /* i*nl */
    shlq $3, %rax
    movq 40(%rsp), %rdi     /* D */
    leaq (%rdi,%rax), %r11   /* r11 = D_row_base */

    /* scale D row by beta */
    vbroadcastsd 8(%rsp), %ymm0   /* beta broadcast */
    xorl %r9d, %r9d         /* l = 0 */
.L_scale_loop:
    cmpq %r15, %r9
    jge .L_scale_done
    movq %r15, %rax
    subq %r9, %rax
    cmpq $4, %rax
    jl  .L_scale_scalar
    vmovupd (%r11,%r9,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%r9,8)
    addq $4, %r9
    jmp .L_scale_loop
.L_scale_scalar:
    vmovsd (%r11,%r9,8), %xmm1
    vmulsd 8(%rsp), %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%r9,8)
    incq %r9
    jmp .L_scale_loop
.L_scale_done:

    /* j loop: for each j, accumulate tmp[i][j] * C[j][*] into D_row */
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %rbx, %rax         /* tmp_row_base */
    movq %rax, %rdi

    xorl %r10d, %r10d       /* j = 0 */
.L_j2_loop:
    cmpq %r13, %r10
    jge .L_j2_done

    /* a = tmp[i][j] */
    vmovsd (%rdi,%r10,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   /* broadcast a */

    /* l loop */
    xorl %r9d, %r9d         /* l = 0 */
.L_l2_loop:
    cmpq %r15, %r9
    jge .L_l2_done

    movq %r15, %rax
    subq %r9, %rax
    cmpq $4, %rax
    jl  .L_l2_scalar

    /* vector case */
    movq 32(%rsp), %rsi     /* C */
    movq %r10, %rax
    imulq %r15, %rax        /* j*nl */
    addq %r9, %rax          /* + l */
    vmovupd (%rsi,%rax,8), %ymm2   /* C[j][l..l+3] */

    vmovupd (%r11,%r9,8), %ymm3    /* D[i][l..l+3] */
    vmulpd %ymm2, %ymm1, %ymm4     /* a*C */
    vaddpd %ymm3, %ymm4, %ymm3     /* D += a*C */
    vmovupd %ymm3, (%r11,%r9,8)

    addq $4, %r9
    jmp .L_l2_loop

.L_l2_scalar:
    /* scalar remainder */
.L_l2_scalar_loop:
    cmpq %r15, %r9
    jge .L_l2_done
    movq 32(%rsp), %rsi     /* C */
    movq %r10, %rax
    imulq %r15, %rax
    addq %r9, %rax
    vmovsd (%rsi,%rax,8), %xmm2    /* C[j][l] */
    vmovsd (%r11,%r9,8), %xmm3     /* D[i][l] */
    vmulsd %xmm2, %xmm1, %xmm2     /* a*C */
    vaddsd %xmm3, %xmm2, %xmm3
    vmovsd %xmm3, (%r11,%r9,8)
    incq %r9
    jmp .L_l2_scalar_loop

.L_l2_done:
    incq %r10               /* j++ */
    jmp .L_j2_loop

.L_j2_done:
    incq %r8                /* i++ */
    jmp .L_i2_loop
.L_i2_done:

    /* Epilogue */
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm2, .-mm2
