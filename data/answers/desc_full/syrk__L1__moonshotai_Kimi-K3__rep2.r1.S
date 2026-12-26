/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * Row-major storage.  Only the lower triangle (j <= i) of C is updated:
 *   C[i][j] = beta*C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k]*A[j][k]
 */
    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push %rbx
    push %r12

    xor  %r8d, %r8d                 /* i = 0 */
.Li_loop:
    cmp  %rdi, %r8
    jge  .Ldone

    /* r10 = &A[i*m] */
    mov  %r8, %r10
    imul %rsi, %r10
    lea  (%rcx,%r10,8), %r10

    /* rbx = &C[i*n] */
    mov  %r8, %rbx
    imul %rdi, %rbx
    lea  (%rdx,%rbx,8), %rbx

    xor  %r9d, %r9d                 /* j = 0 */
.Lj_loop:
    cmp  %r8, %r9
    jg   .Lj_done                   /* loop while j <= i */

    /* r12 = &A[j*m] */
    mov  %r9, %r12
    imul %rsi, %r12
    lea  (%rcx,%r12,8), %r12

    /* ---- dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k] ---- */
    vxorpd %ymm2, %ymm2, %ymm2      /* 4-lane accumulator = 0 */
    xor  %r11d, %r11d               /* k = 0 */
.Lk_vec:
    lea  4(%r11), %rax
    cmp  %rsi, %rax                 /* k + 4 > m ? */
    jg   .Lk_reduce
    vmovupd (%r10,%r11,8), %ymm4
    vmulpd (%r12,%r11,8), %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    add  $4, %r11
    jmp  .Lk_vec
.Lk_reduce:
    /* Reduce ymm2 to a scalar in xmm2[0] BEFORE the scalar tail:
       128-bit VEX ops (vaddsd etc.) zero the upper half of the
       destination register and would destroy lanes 2-3. */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
.Lk_tail:                           /* remaining 0..3 elements */
    cmp  %rsi, %r11
    jge  .Lk_done
    vmovsd (%r10,%r11,8), %xmm4
    vmulsd (%r12,%r11,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    inc  %r11
    jmp  .Lk_tail
.Lk_done:
    /* C[i][j] = beta*C[i][j] + alpha*dot */
    vmulsd (%rbx,%r9,8), %xmm1, %xmm4
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%rbx,%r9,8)

    inc  %r9
    jmp  .Lj_loop
.Lj_done:
    inc  %r8
    jmp  .Li_loop

.Ldone:
    vzeroupper
    pop  %r12
    pop  %rbx
    ret
    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
