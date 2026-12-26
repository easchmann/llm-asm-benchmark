/* gemm: C = alpha * A * B + beta * C
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 * SysV AMD64: rdi=ni rsi=nj rdx=nk xmm0=alpha xmm1=beta
 *             rcx=C r8=A r9=B
 * All matrices row-major. AVX2, 4 doubles/lane, 8 columns per iteration.
 */
    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    push    %rbx
    push    %r13
    push    %r14
    push    %r15

    vbroadcastsd %xmm0, %ymm4        /* alpha in all 4 lanes */
    vbroadcastsd %xmm1, %ymm5        /* beta  in all 4 lanes */

    mov     %rsi, %r13
    shl     $3, %r13                 /* row stride in bytes: nj*8 */

    mov     %rsi, %r14
    and     $-8, %r14                /* column count rounded down to 8 */

    xor     %r10d, %r10d             /* i = 0 */
.L_i:
    cmp     %rdi, %r10
    jge     .L_done

    xor     %r11d, %r11d             /* j = 0 */

/* ---- main loop: 8 columns of C at a time ---- */
.L_j8:
    cmp     %r14, %r11
    jge     .L_j4
    vmulpd  (%rcx,%r11,8), %ymm5, %ymm2     /* acc0 = beta*C[i][j..j+3]   */
    vmulpd  32(%rcx,%r11,8), %ymm5, %ymm3   /* acc1 = beta*C[i][j+4..j+7] */
    lea     (%r9,%r11,8), %r15              /* &B[0][j] */
    xor     %ebx, %ebx                      /* k = 0 */
.L_k8:
    vbroadcastsd (%r8,%rbx,8), %ymm6        /* A[i][k] in all lanes */
    vmulpd  %ymm4, %ymm6, %ymm6             /* alpha*A[i][k] */
    vmulpd  (%r15), %ymm6, %ymm7
    vmulpd  32(%r15), %ymm6, %ymm8
    vaddpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm8, %ymm3, %ymm3
    add     %r13, %r15                      /* next row of B */
    inc     %rbx
    cmp     %rdx, %rbx
    jl      .L_k8
    vmovupd %ymm2, (%rcx,%r11,8)
    vmovupd %ymm3, 32(%rcx,%r11,8)
    add     $8, %r11
    jmp     .L_j8

/* ---- optional 4-column block ---- */
.L_j4:
    lea     4(%r11), %rax
    cmp     %rsi, %rax
    jg      .L_j1
    vmulpd  (%rcx,%r11,8), %ymm5, %ymm2
    lea     (%r9,%r11,8), %r15
    xor     %ebx, %ebx
.L_k4:
    vbroadcastsd (%r8,%rbx,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  (%r15), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    add     %r13, %r15
    inc     %rbx
    cmp     %rdx, %rbx
    jl      .L_k4
    vmovupd %ymm2, (%rcx,%r11,8)
    add     $4, %r11

/* ---- leftover columns (0..3), scalar ---- */
.L_j1:
    cmp     %rsi, %r11
    jge     .L_next_i
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm2     /* beta*C[i][j] */
    lea     (%r9,%r11,8), %r15
    xor     %ebx, %ebx
.L_k1:
    vmovsd  (%r8,%rbx,8), %xmm6             /* A[i][k] */
    vmulsd  %xmm0, %xmm6, %xmm6             /* alpha*A[i][k] */
    vmulsd  (%r15), %xmm6, %xmm6            /* * B[k][j] */
    vaddsd  %xmm6, %xmm2, %xmm2
    add     %r13, %r15
    inc     %rbx
    cmp     %rdx, %rbx
    jl      .L_k1
    vmovsd  %xmm2, (%rcx,%r11,8)
    inc     %r11
    jmp     .L_j1

.L_next_i:
    lea     (%r8,%rdx,8), %r8               /* A += nk (next row) */
    add     %r13, %rcx                      /* C += nj (next row) */
    inc     %r10
    jmp     .L_i

.L_done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %rbx
    ret
    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
