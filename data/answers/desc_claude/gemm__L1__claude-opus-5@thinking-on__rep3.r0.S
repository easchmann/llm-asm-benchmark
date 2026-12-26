/* gemm: C = beta*C + alpha*A*B   (row-major, runtime sizes)
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * ni    -> rdi
 * nj    -> rsi
 * nk    -> rdx
 * alpha -> xmm0
 * beta  -> xmm1
 * C     -> rcx
 * A     -> r8
 * B     -> r9
 *
 * Operation order matches the reference loop nest exactly:
 *   row of C is first scaled by beta, then for each k the whole row is
 *   updated with (alpha*A[i][k]) * B[k][j], accumulated in increasing k.
 */

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp

    vbroadcastsd %xmm0, %ymm0         /* alpha in all lanes */
    vbroadcastsd %xmm1, %ymm1         /* beta  in all lanes */

    mov     %rsi, %r10
    shl     $3, %r10                  /* r10 = nj*8 = row stride of B and C */

    mov     %rsi, %rax
    and     $-4, %rax
    shl     $3, %rax
    mov     %rax, 8(%rsp)             /* limit4 = (nj & ~3)*8 */

    mov     %r9, 0(%rsp)              /* save B base pointer */

/* ---------------------------------------------------------------- */
/*  loop over rows i                                                */
/* ---------------------------------------------------------------- */
.Lrow:
    /* ---- C[i][*] *= beta ---- */
    xor     %rax, %rax
    mov     8(%rsp), %rbx
.Lb4:
    cmp     %rbx, %rax
    jae     .Lb4e
    vmulpd  (%rcx,%rax), %ymm1, %ymm2
    vmovupd %ymm2, (%rcx,%rax)
    add     $32, %rax
    jmp     .Lb4
.Lb4e:
.Lb1:
    cmp     %r10, %rax
    jae     .Lb1e
    vmulsd  (%rcx,%rax), %xmm1, %xmm2
    vmovsd  %xmm2, (%rcx,%rax)
    add     $8, %rax
    jmp     .Lb1
.Lb1e:

    /* ---- k loop ---- */
    mov     0(%rsp), %r9              /* r9  = &B[0][0] (current B row)   */
    mov     %r8, %r11                 /* r11 = &A[i][0] (current A elem)  */
    mov     %rdx, %rbp                /* rbp = remaining k                */

/* ----- 4 k-steps at a time ----- */
.Lk4:
    cmp     $4, %rbp
    jb      .Lk1

    vbroadcastsd (%r11), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3       /* alpha*A[i][k+0] */
    vbroadcastsd 8(%r11), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4       /* alpha*A[i][k+1] */
    vbroadcastsd 16(%r11), %ymm5
    vmulpd  %ymm0, %ymm5, %ymm5       /* alpha*A[i][k+2] */
    vbroadcastsd 24(%r11), %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6       /* alpha*A[i][k+3] */

    lea     (%r9,%r10,1), %r12        /* B row k+1 */
    lea     (%r12,%r10,1), %r13       /* B row k+2 */
    lea     (%r13,%r10,1), %r14       /* B row k+3 */

    xor     %rax, %rax
    mov     8(%rsp), %rbx
.Lk4j4:
    cmp     %rbx, %rax
    jae     .Lk4j4e
    vmovupd (%rcx,%rax), %ymm7
    vmulpd  (%r9,%rax), %ymm3, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7
    vmulpd  (%r12,%rax), %ymm4, %ymm9
    vaddpd  %ymm9, %ymm7, %ymm7
    vmulpd  (%r13,%rax), %ymm5, %ymm10
    vaddpd  %ymm10, %ymm7, %ymm7
    vmulpd  (%r14,%rax), %ymm6, %ymm11
    vaddpd  %ymm11, %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax)
    add     $32, %rax
    jmp     .Lk4j4
.Lk4j4e:
.Lk4j1:
    cmp     %r10, %rax
    jae     .Lk4j1e
    vmovsd  (%rcx,%rax), %xmm7
    vmulsd  (%r9,%rax), %xmm3, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  (%r12,%rax), %xmm4, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  (%r13,%rax), %xmm5, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  (%r14,%rax), %xmm6, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx,%rax)
    add     $8, %rax
    jmp     .Lk4j1
.Lk4j1e:

    add     $32, %r11                 /* A advances 4 elements */
    lea     (%r14,%r10,1), %r9        /* B advances 4 rows     */
    sub     $4, %rbp
    jmp     .Lk4

/* ----- remaining k, one at a time ----- */
.Lk1:
    test    %rbp, %rbp
    jz      .Lkend
.Lk1l:
    vbroadcastsd (%r11), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3       /* alpha*A[i][k] */

    xor     %rax, %rax
    mov     8(%rsp), %rbx
.Lk1j4:
    cmp     %rbx, %rax
    jae     .Lk1j4e
    vmulpd  (%r9,%rax), %ymm3, %ymm7
    vaddpd  (%rcx,%rax), %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax)
    add     $32, %rax
    jmp     .Lk1j4
.Lk1j4e:
.Lk1j1:
    cmp     %r10, %rax
    jae     .Lk1j1e
    vmulsd  (%r9,%rax), %xmm3, %xmm7
    vaddsd  (%rcx,%rax), %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx,%rax)
    add     $8, %rax
    jmp     .Lk1j1
.Lk1j1e:

    add     $8, %r11
    add     %r10, %r9
    dec     %rbp
    jnz     .Lk1l

.Lkend:
    add     %r10, %rcx                /* C += nj  (next row of C) */
    lea     (%r8,%rdx,8), %r8         /* A += nk  (next row of A) */
    dec     %rdi
    jnz     .Lrow

    vzeroupper
    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
