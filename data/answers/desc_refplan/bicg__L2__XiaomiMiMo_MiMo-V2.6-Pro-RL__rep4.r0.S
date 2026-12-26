/* bicg(m, n, A, s, q, p, r)
 *
 *   s = A^T * r ,  q = A * p
 *
 * A is an n x m matrix stored row-major (element (i,j) = A[i*m + j]).
 * s,p have m elements; q,r have n elements.  s and q are outputs only.
 *
 * System V AMD64 ABI:
 *   rdi = m   rsi = n   rdx = A   rcx = s
 *   r8  = q   r9  = p   8(%rsp) = r
 *
 * Implementation:
 *   - zero s (its incoming contents are undefined)
 *   - for every row i:
 *       broadcast r[i], vector loop (4 doubles at a time) for j = 0 .. m&-4
 *         computes q[i] += sum(A[i][j..j+3] * p[j..j+3])
 *         and s[j..j+3] += A[i][j..j+3] * r[i]
 *       scalar loop for the remaining j = (m&-4) .. m-1
 *       reduce the vector accumulator and store q[i]
 *
 * All vector loads/stores are unaligned.  Only caller-saved registers are
 * used and nothing is saved (leaf function).
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           /* r pointer (stack argument) */

        /* ---------- zero s[0 .. m-1] ---------- */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %rcx, %r11              /* running pointer into s */
        movq    %rdi, %rax
        shrq    $2, %rax                /* number of 4-wide stores */
        jz      .Lzero_tail
.Lzero_vec:
        vmovups %ymm0, (%r11)
        addq    $32, %r11
        decq    %rax
        jnz     .Lzero_vec
.Lzero_tail:
        movq    %rdi, %rax
        andq    $3, %rax                /* m % 4 leftover doubles */
        jz      .Lrows_test
.Lzero_scalar:
        movq    $0, (%r11)
        addq    $8, %r11
        decq    %rax
        jnz     .Lzero_scalar

        /* ---------- row loop ---------- */
.Lrows_test:
        testq   %rsi, %rsi
        jz      .Ldone

.Lrow:
        vbroadcastsd (%r10), %ymm3      /* ymm3 = r[i] broadcast */
        vxorpd  %ymm2, %ymm2, %ymm2     /* ymm2 = vector q accumulator */
        vxorpd  %xmm6, %xmm6, %xmm6     /* xmm6 = scalar q accumulator */

        xorq    %rax, %rax              /* j = 0 */
        movq    %rdi, %r11
        andq    $-4, %r11               /* jlimit = m & ~3 */
        jz      .Lscalar                /* no full vector available */

.Lvec:
        vmovupd (%rdx,%rax,8), %ymm4    /* A[i][j..j+3] */
        vmovupd (%r9,%rax,8), %ymm5     /* p[j..j+3] */
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2     /* q acc += A*p            */

        vmulpd  %ymm3, %ymm4, %ymm4     /* A * r[i] */
        vmovupd (%rcx,%rax,8), %ymm5    /* s[j..j+3] */
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%rcx,%rax,8)    /* s[j..j+3] += A*r[i]     */

        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lvec

.Lscalar:
        cmpq    %rdi, %rax
        jae     .Lreduce                /* no scalar tail */
.Lscalar_loop:
        vmovsd  (%rdx,%rax,8), %xmm4    /* A[i][j] */
        vmovsd  (%r9,%rax,8), %xmm5     /* p[j] */
        vmulsd  %xmm5, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6     /* q acc += A[i][j]*p[j]   */

        vmulsd  %xmm3, %xmm4, %xmm4     /* A[i][j] * r[i] */
        vmovsd  (%rcx,%rax,8), %xmm5    /* s[j] */
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%rcx,%rax,8)    /* s[j] += A[i][j]*r[i]    */

        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lscalar_loop

        /* ---------- horizontal reduce into q[i] ---------- */
.Lreduce:
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2     /* 2 lanes */
        vunpckhpd %xmm2, %xmm2, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2     /* 1 lane  */
        vaddsd  %xmm6, %xmm2, %xmm2     /* + scalar tail */
        vmovsd  %xmm2, (%r8)            /* q[i] */

        /* ---------- next row ---------- */
        leaq    (%rdx,%rdi,8), %rdx     /* A += 8*m (next row) */
        addq    $8, %r10                /* r++ */
        addq    $8, %r8                 /* q++ */
        decq    %rsi
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
