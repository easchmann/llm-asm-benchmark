/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Computes, for i = 0 .. m-1 in increasing order (so that rows k > i still
 * hold their original values when read):
 *
 *     B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * A: m x m row-major, unit lower triangular (only strictly-below-diagonal
 *    entries are read).  B: m x n row-major, read and written in place.
 *
 * Only SSE2 / AVX / AVX2 instructions (no FMA, no AVX-512).
 */

    .text
    .globl  trmm
    .type   trmm, @function
    .align  16
trmm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone                      /* m <= 0 */
    test    %rsi, %rsi
    jle     .Ldone                      /* n <= 0 */

    vbroadcastsd %xmm0, %ymm15          /* ymm15 = alpha broadcast         */

    mov     %rdi, %r8                   /* r8  = m                         */
    mov     %rsi, %r9                   /* r9  = n                         */
    mov     %rdx, %r10                  /* r10 = A                         */
    mov     %rcx, %r11                  /* r11 = B                         */

    xor     %r12, %r12                  /* i = 0                           */
    mov     %r11, %r13                  /* r13 = &B[i*n]                   */
    lea     (%r10,%r8,8), %r14          /* r14 = &A[(i+1)*m + i] = A + m   */

    .align  16
.Lrow_loop:
    mov     %r8, %r15
    sub     %r12, %r15
    dec     %r15                        /* r15 = m - i - 1 (# of k values) */

    xor     %rbx, %rbx                  /* j = 0                           */

    /* ---------------- j block of 16 doubles (4 x ymm) ----------------- */
    mov     %r9, %rax
    and     $-16, %rax
    test    %rax, %rax
    je      .Lj4_pre

    .align  16
.Lj16_loop:
    lea     (%r13,%rbx,8), %rcx         /* &B[i*n + j]                     */
    vmovupd (%rcx), %ymm0
    vmovupd 32(%rcx), %ymm1
    vmovupd 64(%rcx), %ymm2
    vmovupd 96(%rcx), %ymm3

    test    %r15, %r15
    je      .Lj16_scale

    mov     %r15, %rdx
    mov     %r14, %rdi                  /* &A[k*m + i], k = i+1            */
    lea     (%rcx,%r9,8), %rsi          /* &B[k*n + j], k = i+1            */
    .align  16
.Lj16_k:
    vbroadcastsd (%rdi), %ymm4
    vmulpd  (%rsi), %ymm4, %ymm5
    vmulpd  32(%rsi), %ymm4, %ymm6
    vmulpd  64(%rsi), %ymm4, %ymm7
    vmulpd  96(%rsi), %ymm4, %ymm8
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm8, %ymm3, %ymm3
    lea     (%rdi,%r8,8), %rdi
    lea     (%rsi,%r9,8), %rsi
    dec     %rdx
    jne     .Lj16_k

.Lj16_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%rcx)
    vmovupd %ymm1, 32(%rcx)
    vmovupd %ymm2, 64(%rcx)
    vmovupd %ymm3, 96(%rcx)

    add     $16, %rbx
    cmp     %rax, %rbx
    jb      .Lj16_loop

    /* ---------------- j block of 4 doubles --------------------------- */
.Lj4_pre:
    mov     %r9, %rax
    and     $-4, %rax
    cmp     %rax, %rbx
    jae     .Lj1_pre

    .align  16
.Lj4_loop:
    lea     (%r13,%rbx,8), %rcx
    vmovupd (%rcx), %ymm0

    test    %r15, %r15
    je      .Lj4_scale

    mov     %r15, %rdx
    mov     %r14, %rdi
    lea     (%rcx,%r9,8), %rsi
    .align  16
.Lj4_k:
    vbroadcastsd (%rdi), %ymm4
    vmulpd  (%rsi), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    lea     (%rdi,%r8,8), %rdi
    lea     (%rsi,%r9,8), %rsi
    dec     %rdx
    jne     .Lj4_k

.Lj4_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)

    add     $4, %rbx
    cmp     %rax, %rbx
    jb      .Lj4_loop

    /* ---------------- scalar tail ------------------------------------ */
.Lj1_pre:
    cmp     %r9, %rbx
    jae     .Lrow_next

    .align  16
.Lj1_loop:
    lea     (%r13,%rbx,8), %rcx
    vmovsd  (%rcx), %xmm0

    test    %r15, %r15
    je      .Lj1_scale

    mov     %r15, %rdx
    mov     %r14, %rdi
    lea     (%rcx,%r9,8), %rsi
    .align  16
.Lj1_k:
    vmovsd  (%rdi), %xmm4
    vmulsd  (%rsi), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    lea     (%rdi,%r8,8), %rdi
    lea     (%rsi,%r9,8), %rsi
    dec     %rdx
    jne     .Lj1_k

.Lj1_scale:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)

    inc     %rbx
    cmp     %r9, %rbx
    jb      .Lj1_loop

    /* ----------------------------------------------------------------- */
.Lrow_next:
    inc     %r12
    lea     (%r13,%r9,8), %r13          /* &B[i*n]       += n              */
    lea     8(%r14,%r8,8), %r14         /* &A[(i+1)*m+i] += m + 1          */
    cmp     %r8, %r12
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
