/* syrk: C := alpha*A*A^T + beta*C, lower triangle (j <= i) only.
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * C is n x n row-major, A is n x m row-major.
 *   for i in [0,n): for j in [0,i]:
 *       C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]
 *
 * Register usage inside the loops:
 *   rdi = n            rsi = m
 *   rcx = A base       rbx = &C[i*n]
 *   r10 = &A[i*m]      r11 = &A[j*m]
 *   r13 = m*8          r14 = n*8
 *   r8  = i            r9  = j
 *   rax, rbp, r15, r12 = scratch / inner pointers & counters
 *   xmm0 = alpha (preserved), xmm1 = beta (preserved)
 */

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdx, %rbx                  /* &C[0][0] */
    movq    %rcx, %r10                  /* &A[0][0] */
    leaq    0(,%rsi,8), %r13            /* row stride of A in bytes */
    leaq    0(,%rdi,8), %r14            /* row stride of C in bytes */
    xorq    %r8, %r8                    /* i = 0 */

.Li_loop:
    xorq    %r9, %r9                    /* j = 0 */
    movq    %rcx, %r11                  /* &A[j*m] = A */

.Lj_dispatch:
    cmpq    %r8, %r9
    ja      .Lj_end                     /* j > i -> row done */
    leaq    3(%r9), %rax
    cmpq    %r8, %rax
    jbe     .Lj4                        /* j+3 <= i -> 4 columns at once */
    jmp     .Lj1

/* ------------------------------------------------------------------ */
/* four columns j, j+1, j+2, j+3 at a time                            */
/* ------------------------------------------------------------------ */
.Lj4:
    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11

    movq    %r10, %rax                  /* ptr into row i       */
    movq    %r11, %rbp                  /* ptr into row j       */
    leaq    (%r11,%r13), %r15           /* ptr into row j+1     */
                                        /* row j+2 = rbp+2*r13  */
                                        /* row j+3 = r15+2*r13  */
    movq    %rsi, %r12
    shrq    $2, %r12                    /* number of 4-element blocks */
    testq   %r12, %r12
    jz      .Lj4_blk_done

.Lj4_k:
    vmovupd (%rax), %ymm6
    vmulpd  (%rbp), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm8, %ymm8
    vmulpd  (%r15), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm9, %ymm9
    vmulpd  (%rbp,%r13,2), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm10, %ymm10
    vmulpd  (%r15,%r13,2), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm11, %ymm11
    addq    $32, %rax
    addq    $32, %rbp
    addq    $32, %r15
    decq    %r12
    jnz     .Lj4_k

.Lj4_blk_done:
    /* horizontal reductions */
    vextractf128 $1, %ymm8, %xmm6
    vaddpd  %xmm6, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm6
    vaddsd  %xmm6, %xmm8, %xmm8

    vextractf128 $1, %ymm9, %xmm6
    vaddpd  %xmm6, %xmm9, %xmm9
    vunpckhpd %xmm9, %xmm9, %xmm6
    vaddsd  %xmm6, %xmm9, %xmm9

    vextractf128 $1, %ymm10, %xmm6
    vaddpd  %xmm6, %xmm10, %xmm10
    vunpckhpd %xmm10, %xmm10, %xmm6
    vaddsd  %xmm6, %xmm10, %xmm10

    vextractf128 $1, %ymm11, %xmm6
    vaddpd  %xmm6, %xmm11, %xmm11
    vunpckhpd %xmm11, %xmm11, %xmm6
    vaddsd  %xmm6, %xmm11, %xmm11

    /* leftover k elements (m mod 4), pointers already positioned */
    movq    %rsi, %r12
    andq    $3, %r12
    jz      .Lj4_store
.Lj4_rem:
    vmovsd  (%rax), %xmm6
    vmulsd  (%rbp), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm8, %xmm8
    vmulsd  (%r15), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm9, %xmm9
    vmulsd  (%rbp,%r13,2), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm10, %xmm10
    vmulsd  (%r15,%r13,2), %xmm6, %xmm7
    vaddsd  %xmm7, %xmm11, %xmm11
    addq    $8, %rax
    addq    $8, %rbp
    addq    $8, %r15
    decq    %r12
    jnz     .Lj4_rem

.Lj4_store:
    vmulsd  %xmm0, %xmm8, %xmm8
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  %xmm0, %xmm10, %xmm10
    vmulsd  %xmm0, %xmm11, %xmm11

    leaq    (%rbx,%r9,8), %rax          /* &C[i*n + j] */

    vmovsd  (%rax), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm8, %xmm8
    vmovsd  %xmm8, (%rax)

    vmovsd  8(%rax), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm9, %xmm9
    vmovsd  %xmm9, 8(%rax)

    vmovsd  16(%rax), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm10, %xmm10
    vmovsd  %xmm10, 16(%rax)

    vmovsd  24(%rax), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm11, %xmm11
    vmovsd  %xmm11, 24(%rax)

    addq    $4, %r9                     /* j += 4 */
    leaq    (%r11,%r13,4), %r11         /* advance A row pointer */
    jmp     .Lj_dispatch

/* ------------------------------------------------------------------ */
/* single column j                                                    */
/* ------------------------------------------------------------------ */
.Lj1:
    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
    xorq    %r12, %r12                  /* k = 0 */

    movq    %rsi, %rax
    shrq    $3, %rax                    /* number of 8-element blocks */
    testq   %rax, %rax
    jz      .Lj1_blk8_done
.Lj1_k8:
    vmovupd (%r10,%r12,8), %ymm6
    vmovupd 32(%r10,%r12,8), %ymm7
    vmulpd  (%r11,%r12,8), %ymm6, %ymm6
    vmulpd  32(%r11,%r12,8), %ymm7, %ymm7
    vaddpd  %ymm6, %ymm8, %ymm8
    vaddpd  %ymm7, %ymm9, %ymm9
    addq    $8, %r12
    decq    %rax
    jnz     .Lj1_k8
.Lj1_blk8_done:
    vaddpd  %ymm9, %ymm8, %ymm8

    movq    %rsi, %rax
    subq    %r12, %rax
    cmpq    $4, %rax
    jb      .Lj1_blk4_done
    vmovupd (%r10,%r12,8), %ymm6
    vmulpd  (%r11,%r12,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm8, %ymm8
    addq    $4, %r12
.Lj1_blk4_done:
    vextractf128 $1, %ymm8, %xmm6
    vaddpd  %xmm6, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm6
    vaddsd  %xmm6, %xmm8, %xmm8

.Lj1_rem:
    cmpq    %rsi, %r12
    jae     .Lj1_store
    vmovsd  (%r10,%r12,8), %xmm6
    vmulsd  (%r11,%r12,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm8, %xmm8
    incq    %r12
    jmp     .Lj1_rem

.Lj1_store:
    vmulsd  %xmm0, %xmm8, %xmm8
    vmovsd  (%rbx,%r9,8), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm8, %xmm8
    vmovsd  %xmm8, (%rbx,%r9,8)

    incq    %r9
    addq    %r13, %r11
    jmp     .Lj_dispatch

/* ------------------------------------------------------------------ */
.Lj_end:
    addq    %r13, %r10                  /* next row of A */
    addq    %r14, %rbx                  /* next row of C */
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
