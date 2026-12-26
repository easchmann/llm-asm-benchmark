    .text
    .globl  syrk
    .type   syrk, @function

/* void syrk(long n, long m, double alpha, double beta,
             double *C, const double *A)
 *
 * rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * For 0 <= j <= i < n (lower triangle, incl. diagonal):
 *     C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k]*A[j][k]
 */
syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    xor     %r12d, %r12d            /* i = 0 */
    mov     %rdx, %rbx              /* rbx = &C[i][0] */
    mov     %rcx, %r13              /* r13 = &A[i][0] */

.Li_loop:
    xor     %r14d, %r14d            /* j = 0 */
    mov     %rcx, %r15              /* r15 = &A[j][0] */

.Lj_loop:
    /* ---- dot product of A rows i and j over k = 0..m-1 ---- */
    xor     %eax, %eax              /* k = 0 */
    vxorpd  %ymm2, %ymm2, %ymm2     /* accumulator 0 */
    vxorpd  %ymm3, %ymm3, %ymm3     /* accumulator 1 */
    mov     %rsi, %r8
    and     $-8, %r8                /* m rounded down to a multiple of 8 */

.Lk8_loop:                          /* 8 doubles per iteration */
    cmp     %r8, %rax
    jae     .Lk8_done
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  (%r15,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd 32(%r13,%rax,8), %ymm5
    vmulpd  32(%r15,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $8, %rax
    jmp     .Lk8_loop
.Lk8_done:

    test    $4, %rsi                /* one 4-wide block if (m & 4) */
    jz      .Lk4_done
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  (%r15,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $4, %rax
.Lk4_done:

    /* horizontal sum: ymm2 + ymm3 -> scalar in xmm2 */
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lks_loop:                          /* remaining 0..3 doubles */
    cmp     %rsi, %rax
    jae     .Lks_done
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  (%r15,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    inc     %rax
    jmp     .Lks_loop
.Lks_done:

    /* C[i][j] = beta*C[i][j] + alpha*dot */
    vmulsd  (%rbx,%r14,8), %xmm1, %xmm3     /* beta * C[i][j] */
    vmulsd  %xmm0, %xmm2, %xmm2             /* alpha * dot    */
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx,%r14,8)

    lea     (%r15,%rsi,8), %r15     /* &A[j+1][0] */
    inc     %r14
    cmp     %r12, %r14              /* while j <= i */
    jbe     .Lj_loop

    lea     (%rbx,%rdi,8), %rbx     /* &C[i+1][0] */
    lea     (%r13,%rsi,8), %r13     /* &A[i+1][0] */
    inc     %r12
    cmp     %rdi, %r12              /* while i < n */
    jb      .Li_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
