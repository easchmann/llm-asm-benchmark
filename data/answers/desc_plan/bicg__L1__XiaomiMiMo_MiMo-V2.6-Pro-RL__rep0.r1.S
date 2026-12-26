/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A : n x m matrix, row-major, element (i,j) is A[i*m + j].
 * s, p : m doubles ; q, r : n doubles ; arrays do not overlap.
 *
 * System V AMD64 ABI:
 *   %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p,
 *   8(%rsp) = r.
 *
 * Register usage:
 *   %rdi  = m                     (never changed)
 *   %rsi  = remaining rows
 *   %rdx  = pointer to current row of A (advanced by 8*m per row)
 *   %rcx  = s (base)
 *   %r8   = running pointer to q[i]
 *   %r9   = p (base)
 *   %r10  = running pointer to r[i]
 *   %r11  = inner loop element countdown
 *   %rax  = j index within a row
 *
 *   %ymm0/%ymm1 = chunks of A
 *   %ymm2       = chunk of p
 *   %ymm3       = broadcast of r[i]
 *   %ymm4/%ymm5 = s update temporaries
 *   %ymm6/%ymm7 = dot product accumulators
 *   %ymm8       = zero vector (Phase A)
 *   %xmm9       = scalar tail accumulator for q[i]
 *
 * Only caller-saved registers are used, no call is made, no stack
 * bytes other than the read of the 7th argument are touched.
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* ---- fetch the 7th argument (r) ---- */
        movq    8(%rsp), %r10

        /* ================= Phase A: s[j] = 0 for j = 0 .. m-1 ================ */
        vxorpd  %ymm8, %ymm8, %ymm8
        movq    %rdi, %r11              /* rem = m  */
        movq    %rcx, %rax              /* ptr = s  */
.Lzero_vec:
        cmpq    $4, %r11
        jb      .Lzero_scalar
        vmovupd %ymm8, (%rax)           /* zero 4 doubles */
        addq    $32, %rax
        subq    $4, %r11
        jmp     .Lzero_vec
.Lzero_scalar:
        testq   %r11, %r11
        jz      .Lzero_done
.Lzero_scalar_loop:
        movq    $0, (%rax)              /* zero one double */
        addq    $8, %rax
        decq    %r11
        jnz     .Lzero_scalar_loop
.Lzero_done:

        /* ================= Phase B: one pass over each row =================== */
        .p2align 4
.Lrow_loop:
        vbroadcastsd (%r10), %ymm3      /* ymm3 = [r[i], r[i], r[i], r[i]] */
        vxorpd  %ymm6, %ymm6, %ymm6     /* acc0 = 0 */
        vxorpd  %ymm7, %ymm7, %ymm7     /* acc1 = 0 */
        vxorpd  %xmm9, %xmm9, %xmm9     /* accS = 0 */
        xorq    %rax, %rax              /* j = 0 */
        movq    %rdi, %r11              /* rem = m */

        /* ---- B1: pair loop, 8 elements per iteration ---- */
        cmpq    $8, %r11
        jb      .Lsingle_test
        .p2align 4
.Lpair_loop:
        /* chunk j .. j+3 */
        vmovupd (%rdx,%rax,8), %ymm0            /* A[i][j..j+3] */
        vmovupd (%r9,%rax,8), %ymm2             /* p[j..j+3]    */
        vmulpd  %ymm2, %ymm0, %ymm4             /* A*p          */
        vaddpd  %ymm4, %ymm6, %ymm6             /* acc0 += A*p  */
        vmulpd  %ymm3, %ymm0, %ymm4             /* r[i]*A       */
        vaddpd  (%rcx,%rax,8), %ymm4, %ymm4     /* s + r[i]*A   */
        vmovupd %ymm4, (%rcx,%rax,8)            /* store s      */

        /* chunk j+4 .. j+7 */
        vmovupd 32(%rdx,%rax,8), %ymm1
        vmovupd 32(%r9,%rax,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm5
        vaddpd  %ymm5, %ymm7, %ymm7             /* acc1 += A*p  */
        vmulpd  %ymm3, %ymm1, %ymm5
        vaddpd  32(%rcx,%rax,8), %ymm5, %ymm5
        vmovupd %ymm5, 32(%rcx,%rax,8)

        addq    $8, %rax
        subq    $8, %r11
        cmpq    $8, %r11
        jae     .Lpair_loop

        /* ---- B2: single 4-element chunk ---- */
.Lsingle_test:
        cmpq    $4, %r11
        jb      .Ltail_test
.Lsingle_loop:
        vmovupd (%rdx,%rax,8), %ymm0
        vmovupd (%r9,%rax,8), %ymm2
        vmulpd  %ymm2, %ymm0, %ymm4
        vaddpd  %ymm4, %ymm6, %ymm6
        vmulpd  %ymm3, %ymm0, %ymm4
        vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rcx,%rax,8)
        addq    $4, %rax
        subq    $4, %r11
        cmpq    $4, %r11
        jae     .Lsingle_loop

        /* ---- B3: scalar tail, 0..3 elements ---- */
.Ltail_test:
        testq   %r11, %r11
        jz      .Lreduce
        .p2align 4
.Ltail_loop:
        vmovsd  (%rdx,%rax,8), %xmm0            /* A[i][j] */
        vmovsd  (%r9,%rax,8), %xmm1             /* p[j]    */
        vmulsd  %xmm1, %xmm0, %xmm1             /* A*p     */
        vaddsd  %xmm1, %xmm9, %xmm9             /* accS += A*p */
        vmulsd  %xmm3, %xmm0, %xmm1             /* r[i]*A  */
        vmovsd  (%rcx,%rax,8), %xmm0            /* s[j]    */
        vaddsd  %xmm1, %xmm0, %xmm0             /* s[j] + r[i]*A */
        vmovsd  %xmm0, (%rcx,%rax,8)
        addq    $1, %rax
        decq    %r11
        jnz     .Ltail_loop

        /* ---- reduce acc0, acc1, accS into q[i] ---- */
.Lreduce:
        vaddpd          %ymm7, %ymm6, %ymm6     /* lane-wise combine            */
        vextractf128    $1, %ymm6, %xmm7        /* high 128 bits                */
        vaddpd          %xmm7, %xmm6, %xmm6     /* two partial sums             */
        vpermilpd       $1, %xmm6, %xmm7        /* swap the two doubles         */
        vaddsd          %xmm7, %xmm6, %xmm6     /* one sum                      */
        vaddsd          %xmm9, %xmm6, %xmm6     /* + scalar tail accumulator    */
        vmovsd          %xmm6, (%r8)            /* q[i] = ...                   */

        /* ---- next row ---- */
        addq    $8, %r8                         /* qPtr++   */
        addq    $8, %r10                        /* rPtr++   */
        leaq    (%rdx,%rdi,8), %rdx             /* A += 8*m */
        decq    %rsi                            /* n--      */
        jnz     .Lrow_loop

        vzeroupper
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
