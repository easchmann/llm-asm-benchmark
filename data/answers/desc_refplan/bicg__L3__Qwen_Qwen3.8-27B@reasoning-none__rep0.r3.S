/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * s = A^T * r
 * q = A * p
 *
 * x86-64 Linux, System V calling convention, AVX/AVX2, AT&T syntax.
 */

    .globl bicg
    .text

bicg:
    /* Arguments (System V):
     *   rdi = m
     *   rsi = n
     *   rdx = A
     *   rcx = s
     *   r8  = q
     *   r9  = p
     *   [rsp+8] = r
     */
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    /* r is at [original_rsp + 8]. After 6 pushes, original_rsp = rsp + 48.
       So r is at [rsp + 56]. */
    mov     r15, [rsp+56]      /* r15 = r */

    /* Save arguments in callee-saved registers */
    mov     rbx, rdi           /* rbx = m */
    mov     r14, rsi           /* r14 = n */
    mov     r12, rdx           /* r12 = A base */
    mov     r13, rcx           /* r13 = s base */
    mov     r10, r8            /* r10 = q */
    mov     r11, r9            /* r11 = p */

    /* Compute m4 = m & ~3 for vector part */
    mov     rax, rbx
    and     rax, -4
    mov     r9, rax            /* r9 = m4 (temp) */

    /* ================================================================
     * Step 1: Zero s[0..m-1]
     * ================================================================ */
    mov     rax, r13           /* rax = s pointer */
    mov     rcx, rbx           /* rcx = m */
    and     rcx, -4            /* rcx = m4 */
    test    rcx, rcx
    jz      .Lzero_scalar

    vpxor   ymm0, ymm0, ymm0
.Lzero_vec:
    vmovupd ymm0, [rax]
    vmovupd [rax], ymm0
    add     rax, 32
    sub     rcx, 4
    jnz     .Lzero_vec

.Lzero_scalar:
    mov     rcx, rbx
    and     rcx, 3             /* rcx = m % 4 */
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
     * ================================================================
     * Registers:
     *   r11 = p pointer (but we need A row pointer too)
     *   Let me reassign:
     *   r11 = p base (we have it)
     *   r12 = A base
     *   r13 = s base
     *   r9  = m4
     *   rbx = m
     *   r14 = n remaining
     *   r15 = r pointer
     *   r10 = q pointer
     *   rax = temp
     */

    /* Setup row loop pointers */
    mov     r12, r12           /* A base already in r12 */
    mov     r10, r10           /* q pointer already in r10 */
    mov     r15, r15           /* r pointer already in r15 */
    mov     r11, r11           /* p pointer already in r11 */

.Lrow_loop:
    test    r14, r14
    jz      .Ldone

    /* Save current row start pointers */
    mov     rax, r12           /* rax = A[i] */
    mov     rcx, r11           /* rcx = p[i] for this row */
    mov     rdx, r13           /* rdx = s pointer for this row */
    mov     rsi, r15           /* rsi = r[i] pointer (just for loading scalar) */

    /* Initialize accumulators */
    vpxor   ymm2, ymm2, ymm2   /* ymm2 = 0 for dot product */

    /* Broadcast r[i] into ymm3 */
    vmovsd  xmm3, [r15]
    vbroadcastsd ymm3, xmm3

    /* Vector inner loop: process 4 doubles at a time */
    mov     rax, r9            /* rax = m4 (number of elements / 4) */
    test    rax, rax
    jz      .Lscalar_inner

.Lvec_inner:
    vmovupd ymm4, [rax*8 + r12]   /* Hmm, let me use explicit pointers */
    /* Let me use separate pointers for A row, p, s */
    /* Re-do with explicit pointer advancement */

.Lvec_inner_fixed:
    /* Load A[i][j..j+3] */
    vmovupd ymm4, [r12]
    /* Load p[j..j+3] */
    vmovupd ymm5, [r11]

    /* Compute A * p and add to accumulator */
    vmulpd  ymm5, ymm4, ymm5
    vaddpd  ymm2, ymm2, ymm5

    /* Compute A * r[i] and add to s[j..j+3] */
    vmulpd  ymm4, ymm4, ymm3
    vmovupd ymm5, [r13]
    vaddpd  ymm5, ymm5, ymm4
    vmovupd [r13], ymm5

    /* Advance pointers */
    add     r12, 32
    add     r11, 32
    add     r13, 32
    sub     rax, 4
    jnz     .Lvec_inner_fixed

.Lscalar_inner:
    /* Reduce ymm2 to scalar */
    vextractf128 xmm5, ymm2, 1
    vaddpd   xmm2, xmm2, xmm5
    vshufpd  xmm5, xmm2, xmm2, 1
    vaddsd   xmm2, xmm2, xmm5

    /* Scalar tail loop */
    mov     rax, rbx
    sub     rax, r9            /* rax = m % 4 */
    test    rax, rax
    jz      .Lstore_q

.Lscalar_inner_loop:
    vmovsd  xmm4, [r12]        /* A[i][j] */
    vmovsd  xmm5, [r11]        /* p[j] */
    vmulsd  xmm4, xmm4, xmm5   /* xmm4 = A*p */
    vaddsd  xmm2, xmm2, xmm4

    /* s[j] += A[i][j] * r[i] */
    vmovsd  xmm5, [r12]        /* reload A[i][j] */
    vmulsd  xmm5, xmm5, [r15]  /* xmm5 = A*r[i] */
    vaddsd  [r13], [r13], xmm5

    add     r12, 8
    add     r11, 8
    add     r13, 8
    dec     rax
    jnz     .Lscalar_inner_loop

.Lstore_q:
    vmovsd  [r10], xmm2        /* q[i] = dot product */

    /* Advance to next row */
    mov     rax, rbx
    shl     rax, 3             /* rax = m * 8 */
    add     r12, rax           /* next A row */
    add     r10, 8             /* next q */
    add     r15, 8             /* next r */

    dec     r14
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .section .note.GNU-stack,"",@progbits
