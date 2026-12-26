/* call-id: 020143 */
/* void bicg(long m, long n, const double *A, double *s, double *q,
             const double *p, const double *r)
 *
 *   s = A^T * r        (m elements)
 *   q = A   * p        (n elements)
 *
 * A is n x m, row-major: A[i*m + j]
 *
 * Register use:
 *   rdi = m
 *   rsi = n
 *   rdx = A (advanced row by row)
 *   rcx = s
 *   r8  = q
 *   r9  = p
 *   r10 = r
 *   r11 = i
 *   rax = j
 *   r12 = m & ~7
 *   r13 = m & ~3
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           /* r pointer (7th argument) */
        pushq   %r12
        pushq   %r13

        /* ---- s[0..m-1] = 0 ---------------------------------------- */
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rdi, %r12
        andq    $-8, %r12               /* m & ~7 */
        movq    %rdi, %r13
        andq    $-4, %r13               /* m & ~3 */

        xorl    %eax, %eax
.Lzero4:
        cmpq    %r13, %rax
        jge     .Lzero1
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lzero4
.Lzero1:
        cmpq    %rdi, %rax
        jge     .Louter_init
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzero1

        /* ---- main loop over rows ---------------------------------- */
.Louter_init:
        xorl    %r11d, %r11d            /* i = 0 */

.Louter:
        cmpq    %rsi, %r11
        jge     .Ldone

        vbroadcastsd (%r10,%r11,8), %ymm1       /* r[i] in all lanes */
        vxorpd  %ymm2, %ymm2, %ymm2             /* q accumulator 0 */
        vxorpd  %ymm3, %ymm3, %ymm3             /* q accumulator 1 */
        xorl    %eax, %eax                      /* j = 0 */

        /* --- 8 doubles per iteration --- */
.Linner8:
        cmpq    %r12, %rax
        jge     .Linner4

        vmovupd (%rdx,%rax,8), %ymm4
        vmovupd 32(%rdx,%rax,8), %ymm5

        /* s[j..] += r[i] * A[i][j..] */
        vmulpd  %ymm1, %ymm4, %ymm6
        vaddpd  (%rcx,%rax,8), %ymm6, %ymm6
        vmovupd %ymm6, (%rcx,%rax,8)

        vmulpd  %ymm1, %ymm5, %ymm7
        vaddpd  32(%rcx,%rax,8), %ymm7, %ymm7
        vmovupd %ymm7, 32(%rcx,%rax,8)

        /* q[i] += A[i][j..] * p[j..] */
        vmulpd  (%r9,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmulpd  32(%r9,%rax,8), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    $8, %rax
        jmp     .Linner8

        /* --- 4 doubles per iteration --- */
.Linner4:
        cmpq    %r13, %rax
        jge     .Linner_tail

        vmovupd (%rdx,%rax,8), %ymm4

        vmulpd  %ymm1, %ymm4, %ymm6
        vaddpd  (%rcx,%rax,8), %ymm6, %ymm6
        vmovupd %ymm6, (%rcx,%rax,8)

        vmulpd  (%r9,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        addq    $4, %rax
        jmp     .Linner4

        /* --- horizontal reduction of q accumulators --- */
.Linner_tail:
        vaddpd  %ymm3, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

        /* --- scalar remainder --- */
.Ltail1:
        cmpq    %rdi, %rax
        jge     .Lrow_done
        vmovsd  (%rdx,%rax,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm6
        vaddsd  (%rcx,%rax,8), %xmm6, %xmm6
        vmovsd  %xmm6, (%rcx,%rax,8)
        vmulsd  (%r9,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        incq    %rax
        jmp     .Ltail1

.Lrow_done:
        vmovsd  %xmm2, (%r8,%r11,8)
        leaq    (%rdx,%rdi,8), %rdx     /* next row */
        incq    %r11
        jmp     .Louter

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        ret
        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
