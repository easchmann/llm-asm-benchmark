/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * A is n x m, row major:  A[i][j] == A[i*m + j]
 *
 *   s[j] = sum_i A[i][j] * r[i]      (A^T * r)
 *   q[i] = sum_j A[i][j] * p[j]      (A * p)
 *
 * System V AMD64 ABI:
 *   %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p,
 *   r is the 7th argument, on the stack at 8(%rsp).
 *
 * Only caller-saved registers are used, so nothing has to be saved.
 */

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        movq    8(%rsp), %r10           /* %r10 = r (7th argument) */

        movq    %rdi, %r11
        andq    $-4, %r11               /* %r11 = m & ~3  (end of vector part) */

        /* ---- s is undefined on entry: zero it out ---------------------- */
        vxorpd  %xmm0, %xmm0, %xmm0     /* zeroes all of %ymm0 */
        xorl    %eax, %eax              /* j = 0 */
.Lzero_vec:
        cmpq    %r11, %rax
        jge     .Lzero_tail
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lzero_vec
.Lzero_tail:
        cmpq    %rdi, %rax
        jge     .Lrows
        vmovsd  %xmm0, (%rcx,%rax,8)
        addq    $1, %rax
        jmp     .Lzero_tail

        /* ---- main loop over the rows of A ---------------------------- */
        .p2align 4
.Lrows:
        testq   %rsi, %rsi
        jle     .Ldone

        vxorpd  %xmm2, %xmm2, %xmm2     /* accumulator for q[i] */
        vbroadcastsd (%r10), %ymm3      /* %ymm3 = r[i] in every lane */

        xorl    %eax, %eax              /* j = 0 */
        .p2align 4
.Lvec:
        cmpq    %r11, %rax
        jge     .Lreduce
        vmovupd (%rdx,%rax,8), %ymm4    /* A[i][j..j+3]             */
        vmovupd (%r9,%rax,8),  %ymm0    /* p[j..j+3]                */
        vmulpd  %ymm0, %ymm4, %ymm5     /* A * p                    */
        vaddpd  %ymm5, %ymm2, %ymm2     /* accumulate into %ymm2    */
        vmovupd (%rcx,%rax,8), %ymm6    /* s[j..j+3]                */
        vmulpd  %ymm3, %ymm4, %ymm5     /* A * r[i]                 */
        vaddpd  %ymm5, %ymm6, %ymm6
        vmovupd %ymm6, (%rcx,%rax,8)    /* s[j..j+3] += A * r[i]    */
        addq    $4, %rax
        jmp     .Lvec

.Lreduce:                               /* horizontal sum of %ymm2 */
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2     /* low lane = full dot product */

        .p2align 4
.Lscalar:                               /* tail j = m & ~3 .. m-1 */
        cmpq    %rdi, %rax
        jge     .Lstore
        vmovsd  (%rdx,%rax,8), %xmm6            /* a = A[i][j]  */
        vmulsd  (%r9,%rax,8), %xmm6, %xmm5      /* a * p[j]     */
        vaddsd  %xmm5, %xmm2, %xmm2             /* q[i] part    */
        vmovsd  (%rcx,%rax,8), %xmm4            /* s[j]         */
        vmulsd  %xmm3, %xmm6, %xmm5             /* a * r[i]     */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx,%rax,8)            /* s[j] += ...  */
        addq    $1, %rax
        jmp     .Lscalar

.Lstore:
        vmovsd  %xmm2, (%r8)            /* q[i] = dot product */
        addq    $8, %r8                 /* next q element     */
        addq    $8, %r10                /* next r element     */
        leaq    (%rdx,%rdi,8), %rdx     /* advance to next row of A */
        decq    %rsi
        jmp     .Lrows

.Ldone:
        vzeroupper
        ret
        .size   bicg, .-bicg
