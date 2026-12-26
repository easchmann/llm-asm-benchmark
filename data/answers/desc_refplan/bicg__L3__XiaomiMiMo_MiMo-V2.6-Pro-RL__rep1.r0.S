/*
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q,
 *           const double *p, const double *r)
 *
 * A is n x m, row-major: A[i*m + j].
 * s -> A^T * r   (m elements)
 * q -> A   * p   (n elements)
 *
 * System V registers:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 * Only caller-saved registers are used, so nothing is saved/restored.
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function

bicg:
        movq    8(%rsp), %r10           /* r10 = pointer to r[]           */
        movq    %rdi, %r11
        andq    $-4, %r11               /* r11 = m & -4, vector col bound */

        /* ---------- s[0..m-1] = 0 (output only, contents undefined) --- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lclr_vec:
        cmpq    %r11, %rax
        jge     .Lclr_tail
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lclr_vec

.Lclr_tail:
        cmpq    %rdi, %rax
        jge     .Lrows
        movq    $0, (%rcx,%rax,8)
        addq    $1, %rax
        jmp     .Lclr_tail

        /* ---------- one pass over the rows -------------------------- */
.Lrows:
        testq   %rsi, %rsi
        jle     .Ldone

.Lrow_loop:
        vxorpd  %ymm2, %ymm2, %ymm2     /* dot accumulator for q[i]      */
        vbroadcastsd (%r10), %ymm3      /* ymm3 = r[i] in every lane     */
        xorl    %eax, %eax              /* j = 0                         */

        /* vector part: j = 0, 4, 8, ... < m & -4                      */
.Lvec:
        cmpq    %r11, %rax
        jge     .Lreduce
        vmovupd (%rdx,%rax,8), %ymm4    /* A[i][j..j+3]                  */
        vmovupd (%r9,%rax,8), %ymm5     /* p[j..j+3]                     */
        vmulpd  %ymm5, %ymm4, %ymm5     /* A * p                         */
        vaddpd  %ymm5, %ymm2, %ymm2     /* q accumulates                 */
        vmulpd  %ymm3, %ymm4, %ymm4     /* A * r[i]                      */
        vmovupd (%rcx,%rax,8), %ymm5    /* s[j..j+3]                     */
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lvec

        /* horizontal sum of ymm2 into lane 0 of xmm2                   */
.Lreduce:
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2
        vmovhlps %xmm2, %xmm2, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2

        /* scalar tail: j = (m & -4) ... m-1                           */
.Lscalar:
        cmpq    %rdi, %rax
        jge     .Lstore
        vmovsd  (%rdx,%rax,8), %xmm4    /* A[i][j]                       */
        vmovsd  (%r9,%rax,8), %xmm5     /* p[j]                          */
        vmulsd  %xmm5, %xmm4, %xmm5     /* A * p[j]                      */
        vaddsd  %xmm5, %xmm2, %xmm2
        vmulsd  %xmm3, %xmm4, %xmm5     /* A * r[i]                      */
        vaddsd  (%rcx,%rax,8), %xmm5, %xmm4
        vmovsd  %xmm4, (%rcx,%rax,8)    /* s[j] += ...                   */
        addq    $1, %rax
        jmp     .Lscalar

.Lstore:
        vmovsd  %xmm2, (%r8)            /* q[i] = row dot p              */
        leaq    (%rdx,%rdi,8), %rdx     /* A += m  (next row)            */
        addq    $8, %r10                /* ++r                           */
        addq    $8, %r8                 /* ++q                           */
        decq    %rsi
        jg      .Lrow_loop

.Ldone:
        vzeroupper
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
