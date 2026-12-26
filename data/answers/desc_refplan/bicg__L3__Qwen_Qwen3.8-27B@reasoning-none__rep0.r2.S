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

    /* r15 = r */
    mov     r15, [rsp+32]      /* after 6 pushes, original rsp+8 is now at rsp+32 */
    /* Let's recalculate:
       initial rsp -> rsp0
       push rbp    -> rsp0-8
       push rbx    -> rsp0-16
       push r12    -> rsp0-24
       push r13    -> rsp0-32
       push r14    -> rsp0-40
       push r15    -> rsp0-48
       So [rsp+48] = original rsp, [rsp+56] = r
       But we haven't used rsp as local stack yet.
       The argument r is at [original_rsp + 8].
       original_rsp = rsp + 48.
       So r is at [rsp + 56].
    */
    mov     r15, [rsp+56]

    /* Save arguments in callee-saved registers to avoid confusion */
    mov     rbx, rdi           /* rbx = m */
    mov     r14, rsi           /* r14 = n */
    mov     r12, rdx           /* r12 = A */
    mov     r13, rcx           /* r13 = s */

    /* Compute m4 = m & ~3 for vector part */
    mov     rax, rbx
    and     rax, -4
    mov     r10, rax           /* r10 = m4 */

    /* ================================================================
     * Step 1: Zero s[0..m-1]
     * ================================================================ */
    mov     rax, r13           /* rax = s */
    mov     rcx, rbx           /* rcx = m */
    and     rcx, -4            /* rcx = m4 */
    test    rcx, rcx
    jz      .Lzero_scalar

    vzeroaps ymm0
.Lzero_vec:
    vmovupd ymm0, [rax]
    vpxor   ymm0, ymm0, ymm0
    vmovupd [rax], ymm0
    add     rax, 32
    sub     rcx, 4
    jnz     .Lzero_vec

.Lzero_scalar:
    mov     rcx, rbx
    and     rcx, 3             /* rcx = m % 4 */
    jz      .Lmain

    vzeroaps xmm0
.Lzero_scalar_loop:
    vmovsd  [rax], xmm0
    add     rax, 8
    dec     rcx
    jnz     .Lzero_scalar_loop

.Lmain:
    /* ================================================================
     * Main loop: for each row i = 0..n-1
     * ================================================================ */
    /*
     * Pointers:
     *   r11 = A row pointer (A[i])
     *   rsi = s pointer (base of s, we'll use r13 for base)
     *   rcx = q pointer
     *   r8  = p pointer
     *   r15 = r pointer
     *   rbx = m
     *   r14 = n (remaining rows)
     *   r10 = m4
     *   rax = temporary
     *   r12 = A base
     *   r13 = s base
     */

    mov     r11, r12           /* r11 = A base */
    mov     rcx, r8            /* rcx = q */
    mov     r8,  r9            /* r8 = p */
    /* r15 already has r */

.Lrow_loop:
    test    r14, r14
    jz      .Ldone

    /* Initialize accumulators */
    vzeroaps ymm2              /* ymm2 = 0 for dot product A[i] . p */

    /* Broadcast r[i] */
    vmovsd  xmm3, [r15]
    vbroadcastsd ymm3, xmm3

    /* Set up inner loop pointers */
    mov     r12, r11           /* r12 = A[i] */
    mov     r13, r13           /* r13 = s base (will use as s pointer in inner loop) */
    /* Wait, r13 is s base. We need a local s pointer. Let's use r13 as the pointer and save base elsewhere.
       Actually, r13 was s base. Let's use rcx for s pointer in inner loop? No, rcx is q.
       Let's use r12 for A[i], r8 for p, and we need s pointer.
       Let's use r13 for s pointer in inner loop, and save s base in another register.
       We have rax, r10, r11, r14, rbx, rcx, r8, r9, r10, r11, r12, r13, r14, r15.
       Let's use:
         r11 = A row pointer
         r12 = s pointer (current)
         rcx = q pointer
         r8  = p pointer
         r15 = r pointer
       */
    /* Reset s pointer to s base for this row */
    /* We need s base. Let's keep it in a register. Let's use rax for s base? No, rax is temp.
       Let's just reload from stack? No, we didn't save it.
       Let's save s base in r13 permanently, and use a different register for s pointer.
       We have r12 free? No, r12 is A base.
       Let's use rsi for s pointer in inner loop. rsi is caller-saved, but we're using it as a local.
    */

    /* Let me restructure register usage for the main loop:
       r11 = A row pointer
       r12 = s pointer (inner)
       rcx = q pointer
       r8  = p pointer
       r15 = r pointer
       rbx = m
       r14 = n remaining
       r10 = m4
       rax = temp
       r9  = temp
    */

    /* We need s base. Let's keep it in r13 (we have it).
       In inner loop, we'll use r12 as s pointer, starting at r13.
    */

    mov     r12, r13           /* r12 = s pointer */

    /* Vector inner loop */
    mov     rax, r10           /* rax = m4 */
    test    rax, rax
    jz      .Lscalar_inner

.Lvec_inner:
    vmovupd ymm4, [r11]        /* ymm4 = A[i][j..j+3] */
    vmovupd ymm5, [r8]         /* ymm5 = p[j..j+3] */
    vmulpd  ymm5, ymm4, ymm5   /* ymm5 = A * p */
    vaddpd  ymm2, ymm2, ymm5   /* ymm2 += A * p */

    vmulpd  ymm4, ymm4, ymm3   /* ymm4 = A * r[i] */
    vmovupd ymm5, [r12]        /* ymm5 = s[j..j+3] */
    vaddpd  ymm5, ymm5, ymm4   /* ymm5 = s + A*r[i] */
    vmovupd [r12], ymm5        /* store s[j..j+3] */

    add     r11, 32
    add     r8,  32
    add     r12, 32
    sub     rax, 4
    jnz     .Lvec_inner

.Lscalar_inner:
    /* Reduce ymm2 to xmm2 */
    vextractf128 xmm5, ymm2, 1
    vaddpd   xmm2, xmm2, xmm5
    vshufpd  xmm5, xmm2, 0, 1
    vaddsd   xmm2, xmm2, xmm5

    /* Scalar inner loop for tail */
    mov     rax, rbx
    sub     rax, r10           /* rax = m % 4 */
    test    rax, rax
    jz      .Lstore_q

.Lscalar_inner_loop:
    vmovsd  xmm4, [r11]        /* xmm4 = A[i][j] */
    vmovsd  xmm5, [r8]         /* xmm5 = p[j] */
    vmulsd  xmm4, xmm4, xmm5   /* xmm4 = A*p */
    vaddsd  xmm2, xmm2, xmm4   /* xmm2 += A*p */

    vmulsd  xmm5, xmm4, [r15]  /* wait, xmm4 is A*p, not A. We need A*r[i].
                                  Let's reload A or save it.
                                  Let's save A[i][j] before overwriting.
    */
    /* Let me redo the scalar part more carefully. */
    /* Actually, let's just reload A[i][j] for the s update. */
    vmovsd  xmm4, [r11]        /* reload A[i][j] */
    vmulsd  xmm5, xmm4, [r15]  /* xmm5 = A*r[i] */
    vaddsd  [r12], [r12], xmm5 /* s[j] += A*r[i] */

    add     r11, 8
    add     r8,  8
    add     r12, 8
    dec     rax
    jnz     .Lscalar_inner_loop

.Lstore_q:
    vmovsd  [rcx], xmm2

    /* Advance row pointers */
    mov     rax, rbx
    shl     rax, 3             /* rax = m * 8 */
    add     r11, rax           /* next A row */
    add     rcx, 8             /* next q */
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
