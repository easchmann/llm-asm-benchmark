/*
 *  bicg(long m, long n, const double *A, double *s, double *q,
 *       const double *p, const double *r)
 *
 *      s = A^T r          (s has m elements)
 *      q = A p            (q has n elements)
 *
 *  A is an n x m matrix stored row-major: A[i][j] == A[i*m + j]
 *  p, s : m elements      q, r : n elements
 *
 *  x86-64, System V ABI, GNU assembler (AT&T), AVX/AVX2 only (no AVX-512).
 *
 *  Fused single pass over the rows of A: for every row i we do
 *      q[i]    = dot(row_i, p)              (dot product)
 *      s[j]   += r[i] * row_i[j]  for all j (outer-product update)
 *  s is zeroed first because it is an output-only accumulator.
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        /* ---- registers -------------------------------------------------
         *  rdi  = m                      rcx = s (base, fixed)
         *  rsi  = n (unused later)       r8  = &q[i] (moving)
         *  rdx  = &A[i][0] (moving)      r9  = p (base, fixed)
         *  rbx  = V = m & ~3             r10 = &r[i] (moving)
         *  r12  = 8*m (row stride)       r11 = j (index in a row)
         *  r13  = rows left (n)          rax = scratch
         * ------------------------------------------------------------- */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        /* 8(%rsp) at entry holds r; after 3 pushes it sits at 32(%rsp),
         * and rsp is 16-byte aligned. */
        movq    32(%rsp), %r10          /* r10 = r */

        movq    %rdi, %r12
        shlq    $3, %r12                /* r12 = 8*m, row stride in bytes */
        movq    %rdi, %rbx
        andq    $-4, %rbx               /* rbx = V = 4*floor(m/4) */
        movq    %rsi, %r13              /* r13 = n (row counter) */

        /* ---- Phase A: zero s[0 .. m-1] ---- */
        vxorpd  %ymm7, %ymm7, %ymm7
        xorl    %r11d, %r11d
.Lzero_vec:
        cmpq    %rbx, %r11
        jae     .Lzero_tail
        vmovupd %ymm7, (%rcx,%r11,8)            /* s[j .. j+3] = 0 */
        addq    $4, %r11
        jmp     .Lzero_vec
.Lzero_tail:
        cmpq    %rdi, %r11
        jae     .Lzero_done
        vmovsd  %xmm7, (%rcx,%r11,8)            /* s[j] = 0 */
        addq    $1, %r11
        jmp     .Lzero_tail
.Lzero_done:

        /* ---- Phase B: one sweep over the rows of A ---- */
        testq   %r13, %r13
        jle     .Ldone

.Lrow:
        vbroadcastsd (%r10), %ymm4              /* ymm4 = r[i] (all lanes) */
        vxorpd  %xmm6, %xmm6, %xmm6             /* q[i] accumulator = 0 */
        xorl    %r11d, %r11d                    /* j = 0 */

        /* ---- vector part: j = 0,4,8,...,V-4 (4 doubles per iteration) ---- */
.Lvec:
        cmpq    %rbx, %r11
        jae     .Ltail
        vmovupd (%rdx,%r11,8), %ymm0            /* A[i][j .. j+3] */
        /* s[j..j+3] += r[i] * A[i][j..j+3] */
        vmovupd (%rcx,%r11,8), %ymm2
        vmulpd  %ymm4, %ymm0, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%rcx,%r11,8)
        /* q[i] += sum_{t=0..3} A[i][j+t] * p[j+t], added in increasing t */
        vmovupd (%r9,%r11,8), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm5
        vaddsd  %xmm5, %xmm6, %xmm6             /* lane 0 */
        vpermilpd $1, %xmm5, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6             /* lane 1 */
        vextractf128 $1, %ymm5, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6             /* lane 2 */
        vpermilpd $1, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6             /* lane 3 */
        addq    $4, %r11
        jmp     .Lvec

        /* ---- scalar tail: j = V .. m-1 (0..3 iterations) ---- */
.Ltail:
        cmpq    %rdi, %r11
        jae     .Lrow_end
        vmovsd  (%rdx,%r11,8), %xmm0            /* a = A[i][j] */
        /* s[j] += r[i] * a */
        vmovsd  (%rcx,%r11,8), %xmm2
        vmulsd  %xmm4, %xmm0, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx,%r11,8)
        /* q[i] += a * p[j] */
        vmulsd  (%r9,%r11,8), %xmm0, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6
        addq    $1, %r11
        jmp     .Ltail

        /* ---- finish this row ---- */
.Lrow_end:
        vmovsd  %xmm6, (%r8)                    /* q[i] = accumulator */
        addq    %r12, %rdx                      /* next row of A (+8*m) */
        addq    $8, %r8                         /* next q element */
        addq    $8, %r10                        /* next r element */
        decq    %r13
        jne     .Lrow

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   bicg, .-bicg
