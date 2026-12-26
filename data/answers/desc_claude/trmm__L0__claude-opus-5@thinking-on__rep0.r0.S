/* trmm: B := alpha * (L^T-style accumulation) as specified
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   for (i = 0; i < m; i++)
 *     for (j = 0; j < n; j++) {
 *       for (k = i+1; k < m; k++)
 *         B[i*n+j] += A[k*m+i] * B[k*n+j];
 *       B[i*n+j] *= alpha;
 *     }
 *
 * Rows of B are processed in increasing i, so rows i+1..m-1 still hold
 * their original (unscaled) values when row i is updated, matching the
 * reference loop nest.
 *
 * Args: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm15       /* ymm15 = alpha x4 */

    movq    %rdi, %r10
    shlq    $3, %r10                 /* r10 = m*8  (A row stride, bytes) */
    movq    %rdi, %r13
    decq    %r13                     /* r13 = kcount = m-1-i, starts at m-1 */
    movq    %rdi, %rax               /* rax = m  (row counter) */

    movq    %rsi, %r11
    shlq    $3, %r11                 /* r11 = n*8  (B row stride, bytes) */

    movq    %rcx, %r9                /* r9 = rowi = B + i*n*8 */
    leaq    (%rdx,%r10), %r12        /* r12 = &A[(i+1)*m + i], i = 0 */

    movq    %rax, %rcx               /* rcx = rows remaining */

    movq    %r11, %rsi
    subq    $128, %rsi               /* rsi = n*8 - 128  (limit for 16-wide) */
    movq    %r11, %rdx
    subq    $64, %rdx                /* rdx = n*8 - 64   (limit for 8-wide)  */
    movq    %r11, %rdi
    subq    $32, %rdi                /* rdi = n*8 - 32   (limit for 4-wide)  */

/* ---------------- loop over rows i ---------------- */
.Lrow_loop:
    leaq    (%r9,%r11), %r14         /* r14 = &B[(i+1)*n] */
    xorq    %rbx, %rbx               /* rbx = j offset in bytes */

/* ---- 16 doubles per iteration ---- */
    cmpq    %rsi, %rbx
    jg      .Lj8_check
.Lj16_loop:
    vmovupd (%r9,%rbx), %ymm0
    vmovupd 32(%r9,%rbx), %ymm1
    vmovupd 64(%r9,%rbx), %ymm2
    vmovupd 96(%r9,%rbx), %ymm3
    movq    %r13, %rbp
    testq   %rbp, %rbp
    jz      .Lj16_scale
    leaq    (%r14,%rbx), %rax
    movq    %r12, %r15
.Lk16_loop:
    vbroadcastsd (%r15), %ymm4
    vmulpd  (%rax), %ymm4, %ymm5
    vmulpd  32(%rax), %ymm4, %ymm6
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  64(%rax), %ymm4, %ymm7
    vmulpd  96(%rax), %ymm4, %ymm8
    vaddpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm8, %ymm3, %ymm3
    addq    %r11, %rax
    addq    %r10, %r15
    decq    %rbp
    jnz     .Lk16_loop
.Lj16_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%r9,%rbx)
    vmovupd %ymm1, 32(%r9,%rbx)
    vmovupd %ymm2, 64(%r9,%rbx)
    vmovupd %ymm3, 96(%r9,%rbx)
    addq    $128, %rbx
    cmpq    %rsi, %rbx
    jle     .Lj16_loop

/* ---- one block of 8 doubles ---- */
.Lj8_check:
    cmpq    %rdx, %rbx
    jg      .Lj4_check
    vmovupd (%r9,%rbx), %ymm0
    vmovupd 32(%r9,%rbx), %ymm1
    movq    %r13, %rbp
    testq   %rbp, %rbp
    jz      .Lj8_scale
    leaq    (%r14,%rbx), %rax
    movq    %r12, %r15
.Lk8_loop:
    vbroadcastsd (%r15), %ymm4
    vmulpd  (%rax), %ymm4, %ymm5
    vmulpd  32(%rax), %ymm4, %ymm6
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    addq    %r11, %rax
    addq    %r10, %r15
    decq    %rbp
    jnz     .Lk8_loop
.Lj8_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%r9,%rbx)
    vmovupd %ymm1, 32(%r9,%rbx)
    addq    $64, %rbx

/* ---- one block of 4 doubles ---- */
.Lj4_check:
    cmpq    %rdi, %rbx
    jg      .Lj1_check
    vmovupd (%r9,%rbx), %ymm0
    movq    %r13, %rbp
    testq   %rbp, %rbp
    jz      .Lj4_scale
    leaq    (%r14,%rbx), %rax
    movq    %r12, %r15
.Lk4_loop:
    vbroadcastsd (%r15), %ymm4
    vmulpd  (%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    %r11, %rax
    addq    %r10, %r15
    decq    %rbp
    jnz     .Lk4_loop
.Lj4_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rbx)
    addq    $32, %rbx

/* ---- scalar tail (0..3 elements) ---- */
.Lj1_check:
    cmpq    %r11, %rbx
    jge     .Lj_done
.Lj1_loop:
    vmovsd  (%r9,%rbx), %xmm0
    movq    %r13, %rbp
    testq   %rbp, %rbp
    jz      .Lj1_scale
    leaq    (%r14,%rbx), %rax
    movq    %r12, %r15
.Lk1_loop:
    vmovsd  (%r15), %xmm4
    vmulsd  (%rax), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    %r11, %rax
    addq    %r10, %r15
    decq    %rbp
    jnz     .Lk1_loop
.Lj1_scale:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rbx)
    addq    $8, %rbx
    cmpq    %r11, %rbx
    jl      .Lj1_loop

.Lj_done:
    addq    %r11, %r9                /* rowi += n*8 */
    leaq    8(%r12,%r10), %r12       /* Acol += (m+1)*8 */
    decq    %r13                     /* kcount-- */
    decq    %rcx
    jnz     .Lrow_loop

    vzeroupper
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
