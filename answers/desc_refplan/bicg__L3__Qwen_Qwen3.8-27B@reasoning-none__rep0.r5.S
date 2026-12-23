/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * s = A^T * r
 * q = A * p
 *
 * x86-64 Linux, System V calling convention, AVX, AT&T syntax.
 *
 * A is n x m row-major. s has m elements, q has n elements.
 * p has m elements, r has n elements.
 */

    .text
    .globl bicg
    .type   bicg, @function

bicg:
    /* Arguments:
     *   rdi = m
     *   rsi = n
     *   rdx = A
     *   rcx = s
     *   r8  = q
     *   r9  = p
     *   [rsp+8] = r
     */

    /* Load r from stack (7th argument) */
    mov     r10, 8(%rsp)       /* r10 = r pointer */

    /* Save arguments in registers we'll use */
    mov     r11, rdi           /* r11 = m */
    mov     r12, rsi           /* r12 = n (remaining rows) */
    mov     r13, rdx           /* r13 = A base */
    mov     r14, rcx           /* r14 = s */
    mov     r15, r8            /* r15 = q */
    mov     r16, r9            /* r16 = p */

    /* Compute m_vec = m & ~3 */
    mov     rax, r11
    and     rax, $-4
    mov     rsi, rax           /* rsi = m & ~3 (vector part length) */

    /* ================================================================
     * Step 1: Zero s[0..m-1]
     * ================================================================ */
    mov     rdi, r14           /* rdi = s pointer */
    mov     rcx, rsi           /* rcx = number of vector groups */
    shr     rcx, 2             /* divide by 4 */
    test    rcx, rcx
    jz      .Lzero_scalar

    vpxor   ymm0, ymm0, ymm0
.Lzero_vec:
    vmovupd ymm0, (rdi)
    add     rdi, 32
    dec     rcx
    jnz     .Lzero_vec

.Lzero_scalar:
    mov     rcx, r11
    and     rcx, $3             /* rcx = m % 4 */
    test    rcx, rcx
    jz      .Lmain

    vpxor   xmm0, xmm0, xmm0
.Lzero_scalar_loop:
    vmovsd  (rdi), xmm0
    add     rdi, 8
    dec     rcx
    jnz     .Lzero_scalar_loop

.Lmain:
    /* ================================================================
     * Main loop: for each row i = 0..n-1
     * r12 = n (remaining rows)
     * r13 = A base (we'll use rdx as row pointer)
     * r10 = r pointer
     * r15 = q pointer
     * r16 = p pointer
     * r14 = s pointer
     * r11 = m
     * rsi = m & ~3
     * ================================================================ */

.Lrow_loop:
    test    r12, r12
    jz      .Ldone

    /* Initialize for this row */
    mov     rdx, r13           /* rdx = A row start */
    mov     rcx, r16           /* rcx = p pointer for this row */
    mov     rbx, r14           /* rbx = s pointer for this row */

    /* Accumulator for q[i] = dot product of A[i] and p */
    vpxor   ymm2, ymm2, ymm2

    /* Load r[i] and broadcast to all 4 lanes */
    vmovsd  xmm3, (r10)
    vbroadcastsd ymm3, xmm3

    /* Vector inner loop: process 4 doubles at a time */
    mov     r8, rsi            /* r8 = number of elements in vector part */
    test    r8, r8
    jz      .Lscalar_inner

.Lvec_inner:
    /* Load A[i][j..j+3] */
    vmovupd ymm4, (rdx)
    /* Load p[j..j+3] */
    vmovupd ymm5, (rcx)

    /* Compute A * p and add to accumulator ymm2 */
    vmulpd  ymm5, ymm4, ymm5
    vaddpd  ymm2, ymm2, ymm5

    /* Compute A * r[i] and add to s[j..j+3] */
    vmulpd  ymm4, ymm4, ymm3
    vmovupd ymm5, (rbx)
    vaddpd  ymm5, ymm5, ymm4
    vmovupd (rbx), ymm5

    /* Advance pointers and decrement count */
    add     rdx, 32
    add     rcx, 32
    add     rbx, 32
    sub     r8, 4
    test    r8, r8
    jnz     .Lvec_inner

.Lscalar_inner:
    /* Reduce ymm2 to scalar sum */
    vextractf128 xmm5, ymm2, 1
    vaddpd   xmm2, xmm2, xmm5
    vshufpd  xmm5, xmm2, xmm2, $1
    vaddsd   xmm2, xmm2, xmm5

    /* Scalar tail loop */
    mov     r8, r11
    sub     r8, rsi            /* r8 = m % 4 (remaining scalar elements) */
    test    r8, r8
    jz      .Lstore_q

.Lscalar_inner_loop:
    /* Load A[i][j] */
    vmovsd  xmm4, (rdx)
    /* Load p[j] */
    vmovsd  xmm5, (rcx)
    /* Compute A[i][j] * p[j] */
    vmulsd  xmm4, xmm4, xmm5
    /* Add to accumulator */
    vaddsd  xmm2, xmm2, xmm4

    /* s[j] += A[i][j] * r[i] */
    /* xmm4 already has A[i][j] * p[j], we need A[i][j] * r[i] */
    /* Reload A[i][j] */
    vmovsd  xmm4, (rdx)
    vmulsd  xmm5, xmm4, (r10)
    vaddsd  (rbx), (rbx), xmm5

    /* Advance pointers */
    add     rdx, 8
    add     rcx, 8
    add     rbx, 8
    dec     r8
    jnz     .Lscalar_inner_loop

.Lstore_q:
    /* Store q[i] */
    vmovsd  (r15), xmm2

    /* Advance to next row */
    add     r13, 8             /* Not needed, rdx is set from r13 each iteration */
    add     r10, 8             /* r pointer advances */
    add     r15, 8             /* q pointer advances */

    dec     r12
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
