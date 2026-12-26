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
    push    rbp
    mov     rbp, rsp

    /* Load r from stack (7th argument) */
    mov     r12, [rbp+40]   /* r12 = r pointer */

    /* Save arguments in callee-saved and other registers */
    /* We need: m, n, A, s, q, p, r */
    /* r12 already has r */
    mov     r13, rdi        /* r13 = m */
    mov     r14, rsi        /* r14 = n */
    mov     r15, rdx        /* r15 = A */

    /* We'll use:
     * r13 = m
     * r14 = n (remaining rows)
     * r15 = A current row pointer
     * r12 = r current pointer
     * r10 = q current pointer
     * r11 = p pointer (constant)
     * r16 = s current pointer
     * r17 = m & ~3 (vector length in elements)
     */
    mov     r10, r8         /* r10 = q */
    mov     r11, r9         /* r11 = p */
    mov     r16, rcx        /* r16 = s */

    /* Compute m_vec = m & ~3 */
    mov     r17, r13
    and     r17, $-4

    /* ================================================================
     * Step 1: Zero s[0..m-1]
     * ================================================================ */
    mov     rax, r16           /* rax = s pointer */
    mov     rcx, r17           /* rcx = number of vector groups (m/4) */
    test    rcx, rcx
    jz      .Lzero_scalar

    vpxor   ymm0, ymm0, ymm0
.Lzero_vec:
    vmovupd ymm0, [rax]
    vmovupd [rax], ymm0
    add     rax, 32
    dec     rcx
    jnz     .Lzero_vec

.Lzero_scalar:
    mov     rcx, r13
    and     rcx, $3             /* rcx = m % 4 */
    jz      .Lmain

    vpxor   xmm0, xmm0, xmm0
.Lzero_scalar_loop:
    vmovsd  [rax], xmm0
    add     rax, 8
    dec     rcx
    jnz     .Lzero_scalar_loop

.Lmain:
    /* ================================================================
     * Main loop: for each row i = 0..n-1
     * r14 = n (remaining rows)
     * r15 = A row pointer
     * r12 = r pointer
     * r10 = q pointer
     * r11 = p pointer
     * r16 = s pointer
     * r17 = m & ~3
     * r13 = m
     * ================================================================ */

.Lrow_loop:
    test    r14, r14
    jz      .Ldone

    /* Initialize for this row */
    mov     rax, r15           /* rax = A[i] row start */
    mov     rcx, r11           /* rcx = p pointer for this row */
    mov     rdx, r16           /* rdx = s pointer for this row */

    /* Accumulator for q[i] = dot product of A[i] and p */
    vpxor   ymm2, ymm2, ymm2

    /* Load r[i] and broadcast to all 4 lanes */
    vmovsd  xmm3, [r12]
    vbroadcastsd ymm3, xmm3

    /* Vector inner loop: process 4 doubles at a time */
    mov     rax, r17           /* rax = number of elements in vector part */
    test    rax, rax
    jz      .Lscalar_inner

.Lvec_inner:
    /* Load A[i][j..j+3] */
    vmovupd ymm4, [rax*8 + r15]
    /* Load p[j..j+3] */
    vmovupd ymm5, [rax*8 + r11]

    /* Compute A * p and add to accumulator ymm2 */
    vmulpd  ymm5, ymm4, ymm5
    vaddpd  ymm2, ymm2, ymm5

    /* Compute A * r[i] and add to s[j..j+3] */
    vmulpd  ymm4, ymm4, ymm3
    vmovupd ymm5, [rax*8 + r16]
    vaddpd  ymm5, ymm5, ymm4
    vmovupd [rax*8 + r16], ymm5

    /* Move to next group of 4 */
    /* We use rax as index, but it's easier to just use pointers */
    /* Let me restructure: use separate pointers and decrement rax by 4 */
    
    /* Actually, let me use pointer-based approach with a counter */
    /* Let's use rax as remaining count of elements */
    sub     rax, 4
    /* Advance pointers by 32 bytes */
    add     r15, 32
    add     r11, 32
    add     r16, 32
    test    rax, rax
    jnz     .Lvec_inner

.Lscalar_inner:
    /* Reduce ymm2 to scalar sum */
    vextractf128 xmm5, ymm2, 1
    vaddpd   xmm2, xmm2, xmm5
    vshufpd  xmm5, xmm2, xmm2, $1
    vaddsd   xmm2, xmm2, xmm5

    /* Scalar tail loop */
    mov     rax, r13
    sub     rax, r17           /* rax = m % 4 (remaining scalar elements) */
    test    rax, rax
    jz      .Lstore_q

.Lscalar_inner_loop:
    /* Load A[i][j] */
    vmovsd  xmm4, [r15]
    /* Load p[j] */
    vmovsd  xmm5, [r11]
    /* Compute A[i][j] * p[j] */
    vmulsd  xmm4, xmm4, xmm5
    /* Add to accumulator */
    vaddsd  xmm2, xmm2, xmm4

    /* s[j] += A[i][j] * r[i] */
    /* xmm4 already has A[i][j], multiply by r[i] */
    vmulsd  xmm5, xmm4, [r12]
    vaddsd  [r16], [r16], xmm5

    /* Advance pointers */
    add     r15, 8
    add     r11, 8
    add     r16, 8
    dec     rax
    jnz     .Lscalar_inner_loop

.Lstore_q:
    /* Store q[i] */
    vmovsd  [r10], xmm2

    /* Advance to next row */
    /* r15 already points to end of current row (after vector + scalar loops) */
    /* r10, r12 advance by 8 bytes */
    add     r10, 8
    add     r12, 8

    dec     r14
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     rbp
    ret

    .section .note.GNU-stack,"",@progbits
