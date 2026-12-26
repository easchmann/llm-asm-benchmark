/*
 *  void bicg(long m, long n, const double *A, double *s, double *q,
 *            const double *p, const double *r);
 *
 *  A : n x m matrix, row major  ->  A[i][j] == A[i*m + j]
 *  s, p : m doubles ;  q, r : n doubles
 *
 *  for (j = 0; j < m; ++j) s[j] = 0.0;
 *  for (i = 0; i < n; ++i) {
 *      q[i] = sum_j A[i][j] * p[j];
 *      for (j = 0; j < m; ++j)
 *          s[j] += r[i] * A[i][j];
 *  }
 *
 *  GNU as, AT&T syntax, x86-64 SysV ABI.  No external calls.
 *  All code is VEX-encoded AVX (128/256 bit), no AVX-512, no FMA.
 *
 *  Register usage (no callee-saved register is touched, no stack is used):
 *      rdi = m                          rsi  = remaining rows
 *      rdx = A + i*m  (current row)     rcx  = s (base)
 *      r8  = q + i    (current q slot)  r9   = p (base)
 *      r10 = r + i    (current r slot)  r11  = j (column index)
 *      rax = m & ~3   (length of the vectorised part)
 *      ymm5 = r[i] broadcast, xmm6 = r[i]
 *      ymm3/ymm7 = dot product partial sums, xmm4 = q[i] accumulator
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        .cfi_startproc

        /* 7th parameter (r) arrives on the stack */
        movq    8(%rsp), %r10

        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = 4 * (m/4) */

        /* ---------------- s[] = 0.0 ---------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %r11d, %r11d
        .p2align 4
.Lzero_vec:
        cmpq    %rax, %r11
        jae     .Lzero_tail
        vmovups %ymm0, (%rcx,%r11,8)    /* 4 doubles at a time */
        addq    $4, %r11
        jmp     .Lzero_vec
        .p2align 4
.Lzero_tail:
        cmpq    %rdi, %r11
        jae     .Lrows
        vmovsd  %xmm0, (%rcx,%r11,8)    /* remaining < 4 elements */
        addq    $1, %r11
        jmp     .Lzero_tail

        /* ---------------- main loop over the rows ---------------- */
        .p2align 4
.Lrows:
        testq   %rsi, %rsi
        jle     .Ldone
        .p2align 4
.Lrow:
        vbroadcastsd (%r10), %ymm5      /* ymm5 = r[i] */
        vmovsd  (%r10), %xmm6           /* xmm6 = r[i] for the scalar tail */
        vxorpd  %ymm3, %ymm3, %ymm3     /* dot partial sums, acc A */
        vxorpd  %ymm7, %ymm7, %ymm7     /* dot partial sums, acc B */
        xorl    %r11d, %r11d

        cmpq    %rax, %r11
        jae     .Lreduce

        .p2align 4
.Lvec:
        /* ---- 4 columns starting at j : acc A ---- */
        vmovupd (%rdx,%r11,8), %ymm0    /* A[i][j..j+3] */
        vmovupd (%r9,%r11,8),  %ymm1    /* p[j..j+3]    */
        vmulpd  %ymm1, %ymm0, %ymm2     /* A * p        */
        vaddpd  %ymm2, %ymm3, %ymm3     /* q partial    */
        vmulpd  %ymm5, %ymm0, %ymm2     /* r[i] * A     */
        vmovupd (%rcx,%r11,8), %ymm4    /* s[j..j+3]    */
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd %ymm2, (%rcx,%r11,8)    /* s[j] += r[i]*A */
        addq    $4, %r11
        cmpq    %rax, %r11
        jae     .Lreduce

        /* ---- next 4 columns : acc B (breaks the accumulator chain) ---- */
        vmovupd (%rdx,%r11,8), %ymm0
        vmovupd (%r9,%r11,8),  %ymm1
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm7, %ymm7
        vmulpd  %ymm5, %ymm0, %ymm2
        vmovupd (%rcx,%r11,8), %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd %ymm2, (%rcx,%r11,8)
        addq    $4, %r11
        cmpq    %rax, %r11
        jb      .Lvec

        /* -------- horizontal sum of the dot product lane sums -------- */
.Lreduce:
        vaddpd  %ymm7, %ymm3, %ymm3     /* acc B + acc A */
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm3, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4     /* xmm4[0] = q[i] so far */

        /* -------- scalar tail: the last m & 3 columns -------- */
        cmpq    %rdi, %r11
        jae     .Lq_store
        .p2align 4
.Ltail:
        vmovsd  (%rdx,%r11,8), %xmm0    /* A[i][j] */
        vmovsd  (%r9,%r11,8),  %xmm1    /* p[j]    */
        vmulsd  %xmm1, %xmm0, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm4     /* q[i]  += A[i][j]*p[j] */
        vmulsd  %xmm6, %xmm0, %xmm2     /* r[i]*A[i][j] */
        vmovsd  (%rcx,%r11,8), %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx,%r11,8)    /* s[j] += r[i]*A[i][j] */
        addq    $1, %r11
        cmpq    %rdi, %r11
        jb      .Ltail

        /* ---------------- next row ---------------- */
.Lq_store:
        vmovsd  %xmm4, (%r8)            /* q[i] */
        addq    $8, %r8
        addq    $8, %r10                /* r ++ */
        leaq    (%rdx,%rdi,8), %rdx     /* A row pointer += m doubles */
        decq    %rsi
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret
        .cfi_endproc

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
