/*
 * void bicg(long m, long n, const double *A, double *s,
 *           double *q, const double *p, const double *r);
 *
 * A  : n x m matrix, row major   (element (i,j) is A[i*m + j])
 * s,p: m elements ; q,r : n elements
 * s and q are output only and may be cleared freely.
 *
 * System V AMD64 ABI:
 *   rdi = m   rsi = n   rdx = A   rcx = s   r8 = q   r9 = p   8(%rsp) = r
 *
 * Registers while running:
 *   rdi = m (kept)                  rsi = remaining rows
 *   rdx = pointer to current row    rcx = base of s
 *   r8  = pointer to q[i]           r9  = base of p
 *   r10 = pointer to r[i]           r11 = m & ~3
 *   rax = column index j
 *
 * ymm3 = broadcast of r[i];  ymm2/ymm6 = accumulation of the dot product
 * of the row with p (two independent accumulators, 8 columns per turn).
 *
 * Only caller-saved registers are used, no stack is touched and nothing
 * but the caller's own data is read or modified.
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           /* r10 = &r[0] (7th argument)      */
        movq    %rdi, %r11
        andq    $-4, %r11               /* r11 = m & ~3                    */

        /* ---------- s[j] = 0, j = 0 .. m-1 --------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lclr_vec:
        cmpq    %r11, %rax
        jge     .Lclr_scal
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lclr_vec

.Lclr_scal:
        cmpq    %rdi, %rax
        jge     .Lrow
        movq    $0, (%rcx,%rax,8)
        addq    $1, %rax
        jmp     .Lclr_scal

        /* ---------- rows -------------------------------------------- */
.Lrow:
        vbroadcastsd (%r10), %ymm3      /* ymm3 = r[i]                     */
        vxorpd  %ymm2, %ymm2, %ymm2     /* dot part 0..3                   */
        vxorpd  %ymm6, %ymm6, %ymm6     /* dot part 4..7                   */
        xorl    %eax, %eax

        /*
         * Number of 4-column blocks is (m & ~3)/4; its parity is bit 2 of
         * m.  When it is odd, one 4-block is peeled so that the remaining
         * number of blocks is even and the 8-wide loop below can test
         * simply "j < m & ~3" without ever reading outside of the row.
         */
        testb   $4, %dil
        jz      .Lvec8

        /* one 4-column block */
        vmovupd (%rdx,%rax,8), %ymm0            /* A[i][j .. j+3]         */
        vmulpd  (%r9,%rax,8), %ymm0, %ymm1      /* A * p                  */
        vaddpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm3, %ymm0, %ymm1             /* A * r[i]               */
        vaddpd  (%rcx,%rax,8), %ymm1, %ymm1     /* s + A*r[i]             */
        vmovupd %ymm1, (%rcx,%rax,8)
        addq    $4, %rax

.Lvec8:
        cmpq    %r11, %rax
        jge     .Lreduce

        vmovupd (%rdx,%rax,8), %ymm0
        vmovupd 32(%rdx,%rax,8), %ymm7
        vmulpd  (%r9,%rax,8), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2             /* dot += A[0..3]*p      */
        vmulpd  32(%r9,%rax,8), %ymm7, %ymm1
        vaddpd  %ymm1, %ymm6, %ymm6             /* dot += A[4..7]*p      */
        vmulpd  %ymm3, %ymm0, %ymm1
        vaddpd  (%rcx,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rcx,%rax,8)             /* s[0..3] += A*r[i]     */
        vmulpd  %ymm3, %ymm7, %ymm1
        vaddpd  32(%rcx,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, 32(%rcx,%rax,8)           /* s[4..7] += A*r[i]     */
        addq    $8, %rax
        jmp     .Lvec8

        /* horizontal sum of the vector part into xmm4[0] */
.Lreduce:
        vaddpd   %ymm6, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm4
        vaddpd   %xmm4, %xmm2, %xmm4             /* (a0+a2, a1+a3)       */
        vunpckhpd %xmm4, %xmm4, %xmm5            /* (a1+a3, ...)         */
        vaddsd   %xmm5, %xmm4, %xmm4             /* dot = a0+a1+a2+a3    */

        /* scalar tail: the remaining 0..3 columns */
.Lscal:
        cmpq    %rdi, %rax
        jge     .Lstore
        vmovsd  (%rdx,%rax,8), %xmm5             /* A[i][j]              */
        vmulsd  (%r9,%rax,8), %xmm5, %xmm6       /* A*p                  */
        vaddsd  %xmm6, %xmm4, %xmm4
        vmulsd  %xmm3, %xmm5, %xmm6              /* A*r[i]               */
        vaddsd  (%rcx,%rax,8), %xmm6, %xmm6
        vmovsd  %xmm6, (%rcx,%rax,8)             /* s[j] += A*r[i]       */
        addq    $1, %rax
        jmp     .Lscal

        /* q[i] and next row */
.Lstore:
        vmovsd  %xmm4, (%r8)                     /* q[i] = dot           */
        addq    $8, %r8                          /* q++                  */
        addq    $8, %r10                         /* r++                  */
        leaq    (%rdx,%rdi,8), %rdx              /* A += 8*m bytes       */
        subq    $1, %rsi
        jnz     .Lrow

        vzeroupper
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
