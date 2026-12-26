/*
 *  void bicg(long m, long n, const double *A, double *s, double *q,
 *            const double *p, const double *r);
 *
 *  A is n x m, row-major.  s and p have m elements, q and r have n elements.
 *
 *  System V AMD64 ABI registers:
 *      rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 *  Registers used:
 *      rdi  = m (kept for the whole call)
 *      rsi  = number of rows left
 *      rdx  = pointer to the current row of A
 *      rcx  = base of s (kept for the whole call)
 *      r8   = pointer to the current q[i]
 *      r9   = base of p (kept for the whole call)
 *      r10  = pointer to the current r[i]
 *      r11  = m & ~3   (length of the vector part)
 *      rax  = column index j
 *      ymm2 = running dot product of the row with p
 *      ymm3 = r[i] broadcast to all four lanes
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           /* r */
        movq    %rdi, %r11
        andq    $-4, %r11               /* r11 = m & ~3 */

        /* ---- 1. zero out s ---------------------------------------- */
        xorl    %eax, %eax
        vxorpd  %ymm0, %ymm0, %ymm0
.Lclear_vec:
        cmpq    %r11, %rax
        jge     .Lclear_scalar
        vmovupd %ymm0, (%rcx,%rax,8)    /* s[j..j+3] = 0 */
        addq    $4, %rax
        jmp     .Lclear_vec

.Lclear_scalar:
        cmpq    %rdi, %rax
        jge     .Lrows
.Lclear_loop:
        movq    $0, (%rcx,%rax,8)       /* s[j] = 0 */
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lclear_loop

        /* ---- 2. row loop ------------------------------------------ */
.Lrows:
        testq   %rsi, %rsi
        jz      .Ldone

.Lrow:
        vbroadcastsd (%r10), %ymm3      /* ymm3 = r[i] in all lanes */
        vxorpd  %ymm2, %ymm2, %ymm2     /* dot accumulator = 0 */
        xorl    %eax, %eax

        /* --- vector part: 4 columns at a time ---------------------- */
.Lvec:
        cmpq    %r11, %rax
        jge     .Lreduce
        vmovupd (%rdx,%rax,8), %ymm0    /* A[i][j..j+3]  */
        vmovupd (%r9,%rax,8), %ymm1     /* p[j..j+3]     */
        vmulpd  %ymm1, %ymm0, %ymm4     /* A * p         */
        vaddpd  %ymm4, %ymm2, %ymm2     /* accumulate    */
        vmulpd  %ymm3, %ymm0, %ymm4     /* A * r[i]      */
        vmovupd (%rcx,%rax,8), %ymm5    /* s[j..j+3]     */
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%rcx,%rax,8)    /* store         */
        addq    $4, %rax
        jmp     .Lvec

        /* --- reduce ymm2 to one scalar ----------------------------- */
.Lreduce:
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2     /* [a0+a2, a1+a3, ...]        */
        vunpckhpd %xmm2, %xmm2, %xmm5   /* xmm5[0] == xmm2[1]         */
        vaddsd  %xmm5, %xmm2, %xmm2     /* xmm2[0] = full vector sum  */

        /* --- scalar tail ------------------------------------------- */
.Lscalar:
        cmpq    %rdi, %rax
        jge     .Lrow_end
        vmovsd  (%rdx,%rax,8), %xmm0    /* a = A[i][j]        */
        vmulsd  (%r9,%rax,8), %xmm0, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2     /* sum += a * p[j]    */
        vmulsd  %xmm3, %xmm0, %xmm4     /* a * r[i]           */
        vmovsd  (%rcx,%rax,8), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%rcx,%rax,8)    /* s[j] += a * r[i]   */
        incq    %rax
        jmp     .Lscalar

.Lrow_end:
        vmovsd  %xmm2, (%r8)            /* q[i] = sum         */
        leaq    (%rdx,%rdi,8), %rdx     /* next row: A += 8*m */
        addq    $8, %r8
        addq    $8, %r10
        decq    %rsi
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
