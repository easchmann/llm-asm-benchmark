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
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 16          /* red zone / alignment padding */

    /* Arguments (System V):
     *   rdi = m
     *   rsi = n
     *   rdx = A
     *   rcx = s
     *   r8  = q
     *   r9  = p
     *   [rsp+16+8] = r   (after pushes, original rsp+8 is now at rsp+16)
     */
    mov     r15, [rsp+16]        /* r15 = r */

    mov     rbx, rdi             /* rbx = m */
    mov     r14, rsi             /* r14 = n */
    mov     r12, rdx             /* r12 = A */
    mov     r13, rcx             /* r13 = s */

    /* Compute vector-part count: m4 = m & ~3 (number of elements divisible by 4) */
    mov     rax, rbx
    and     rax, -4
    mov     r10, rax             /* r10 = m4 (vector part element count) */

    /* ================================================================
     * Step 1: Zero s[0..m-1]
     * ================================================================ */
    mov     rax, r13             /* rax = pointer to s */
    mov     rcx, rbx             /* rcx = m */
    and     rcx, -4              /* rcx = m4 (multiple of 4) */
    test    rcx, rcx
    jz      .Lzero_scalar
    xorpd   xmm0, xmm0
    vinsertf128 ymm0, ymm0, xmm0, 1   /* ymm0 = 32-bit zeros */
.Lzero_vec:
    vmovupd ymm0, [rax]
    vpxor   ymm0, ymm0, ymm0
    vmovupd [rax], ymm0
    add     rax, 32
    sub     rcx, 4
    jnz     .Lzero_vec
.Lzero_scalar:
    mov     rcx, rbx
    and     rcx, 3               /* rcx = m % 4 */
    jz      .Lmain
    xorpd   xmm0, xmm0
.Lzero_scalar_loop:
    vmovsd  [rax], xmm0
    add     rax, 8
    dec     rcx
    jnz     .Lzero_scalar_loop

.Lmain:
    /* ================================================================
     * Main loop: for each row i = 0..n-1
     * ================================================================ */
    vzeroupper

    mov     r11, r12             /* r11 = current row pointer (A[i]) */
    mov     rsi, r13             /* rsi = s pointer */
    mov     r9,  r8              /* r9  = q pointer */
    mov     rcx, r9              /* wait, r9 is already q. Let me use rcx for q */
    mov     rcx, r8              /* rcx = q pointer */
    mov     r8,  r9              /* r8 = p pointer (was r9 originally? No, r9 was p) */

    /* Actually let me re-assign clearly:
     *   r11 = A row pointer
     *   rsi = s pointer (output, m elements)
     *   rcx = q pointer (output, n elements)
     *   r8  = p pointer (input, m elements)
     *   r15 = r pointer (input, n elements)
     *   rbx = m
     *   r14 = n (remaining rows)
     *   r10 = m4 (vector part element count)
     *   rax = temporary
     */

    /* Set up pointers properly */
    mov     r11, r12             /* r11 = A (row 0) */
    mov     rsi, r13             /* rsi = s */
    mov     rcx, r8              /* rcx = q */
    mov     r8,  r9              /* r8 = p */
    mov     r15, [rsp+16]        /* r15 = r (reload to be safe) */

.Lrow_loop:
    test    r14, r14
    jz      .Ldone

    /* For this row:
     *   ymm2 = 0.0 (4-lane accumulator for A[i] dot p)
     *   Load r[i] and broadcast to ymm3
     */
    vzeroaps ymm2

    vmovsd  xmm3, [r15]
    vbroadcastsd ymm3, xmm3     /* ymm3 = [r[i], r[i], r[i], r[i]] */

    /* Pointers for this row */
    mov     r12, r11             /* r12 = A[i] pointer */
    mov     r13, rsi             /* r13 = s pointer */
    mov     r9,  r8              /* r9  = p pointer */

    /* ============================================================
     * Vector inner loop: 4 doubles per iteration
     * ============================================================ */
    mov     rax, r10             /* rax = m4, number of elements in vector part */
    test    rax, rax
    jz      .Lscalar_inner

.Lvec_inner:
    test    rax, rax
    jz      .Lscalar_inner

    /* Load A[i][j..j+3] into ymm4 */
    vmovupd ymm4, [r12]
    /* Load p[j..j+3] into ymm5 */
    vmovupd ymm5, [r9]
    /* ymm5 = A * p */
    vmulpd  ymm5, ymm4, ymm5
    /* ymm2 += A * p */
    vaddpd  ymm2, ymm2, ymm5
    /* ymm4 = A * r[i] */
    vmulpd  ymm4, ymm4, ymm3
    /* Load s[j..j+3] into ymm5, add A*r[i], store back */
    vmovupd ymm5, [r13]
    vaddpd  ymm5, ymm5, ymm4
    vmovupd [r13], ymm5

    add     r12, 32
    add     r9,  32
    add     r13, 32
    sub     rax, 4
    jmp     .Lvec_inner

    /* ============================================================
     * Reduce ymm2 to scalar in xmm2
     * ============================================================ */
.Lscalar_inner:
    /* ymm2 = [s0, s1, s2, s3] */
    vextractf128 xmm5, ymm2, 1   /* xmm5 = [s2, s3] */
    vaddpd   xmm2, xmm2, xmm5   /* xmm2 = [s0+s2, s1+s3] */
    /* Now reduce [s0+s2, s1+s3] to scalar */
    /* Swap the two doubles using a shuffle */
    vshufpd  xmm5, xmm2, 0, 1   /* xmm5 = [s1+s3, s0+s2] */
    vaddsd   xmm2, xmm2, xmm5   /* xmm2.low = (s0+s2) + (s1+s3) */

    /* ============================================================
     * Scalar inner loop: tail elements
     * ============================================================ */
    mov     rax, rbx             /* rax = m */
    sub     rax, r10             /* rax = m - m4 = m % 4 */
    test    rax, rax
    jz      .Lstore_q

.Lscalar_inner_loop:
    test    rax, rax
    jz      .Lstore_q

    /* Load A[i][j] */
    vmovsd  xmm4, [r12]
    /* Load p[j] */
    vmovsd  xmm5, [r9]
    /* A[i][j] * p[j] */
    vmulsd  xmm4, xmm4, xmm5
    /* Accumulate into xmm2 */
    vaddsd  xmm2, xmm2, xmm4
    /* s[j] += A[i][j] * r[i] */
    vmulsd  xmm5, xmm4, [r15]   /* wait, xmm4 was overwritten. Let me fix. */

    /* Actually, I need A[i][j] * r[i]. Let me reload A[i][j]. */
    vmovsd  xmm4, [r12]
    vmulsd  xmm5, xmm4, [r15]
    vaddsd  [r13], [r13], xmm5

    add     r12, 8
    add     r9,  8
    add     r13, 8
    dec     rax
    jmp     .Lscalar_inner_loop

    /* ============================================================
     * Store q[i] = scalar sum
     * ============================================================ */
.Lstore_q:
    vmovsd  [rcx], xmm2

    /* Advance row pointers */
    mov     rax, rbx
    shl     rax, 3               /* rax = m * 8 */
    add     r11, rax             /* r11 = A row pointer */
    add     rcx, 8               /* rcx = q pointer */
    add     r15, 8               /* r15 = r pointer */

    /* Reset s pointer to start (since s is m elements, we need to reset each row) */
    mov     rsi, [rsp+16]        /* no wait, s is r13 originally... 
                                    Actually, we saved s in r13 at the beginning.
                                    Let me use that. */
    mov     rsi, r13

    dec     r14
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    add     rsp, 16
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .section .note.GNU-stack,"",@progbits
