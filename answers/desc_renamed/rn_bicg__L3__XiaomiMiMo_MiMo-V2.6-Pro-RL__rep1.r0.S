/* fwd_bwd_apply -- x86-64 implementation (GNU as, AT&T syntax, System V ABI).
 *
 *   void fwd_bwd_apply(const double *w, double *g, const double *M, long cols,
 *                      double *h, const double *z, long rows);
 *
 *   rdi = w  (const double *, cols elements)
 *   rsi = g  (double *, rows elements)          -- output only
 *   rdx = M  (rows x cols, column-major: M[j*rows+i])
 *   rcx = cols
 *   r8  = h  (double *, cols elements)          -- output only
 *   r9  = z  (const double *, rows elements)
 *   8(%rsp) = rows
 *
 * For every column j (0 .. cols-1):
 *      g[i]   += M[j*rows+i] * w[j]        i = 0 .. rows-1
 *      h[j]    = sum_i M[j*rows+i] * z[i]
 *
 * M is streamed once (one column at a time) so both products share the same
 * memory traffic.  The vector part uses AVX (4 doubles per iteration), the
 * 1-3 remaining rows use scalar VEX-encoded SSE2 operations.
 *
 * No function is called, therefore only caller-saved registers are used and
 * the stack frame is left completely untouched.
 */

        .text
        .globl  fwd_bwd_apply
        .type   fwd_bwd_apply, @function
        .p2align 4
fwd_bwd_apply:
        /* r10 = rows*8                 (bytes per matrix column)          */
        /* r11 = (rows*8) & ~31          (byte offset ending the vector part)*/
        /* rax = byte offset inside the current column                      */
        movq    8(%rsp), %r10
        shlq    $3, %r10
        movq    %r10, %r11
        andq    $-32, %r11

        /* g is an output array: clear it (it may contain anything).        */
        xorl    %eax, %eax
        vpxor   %ymm0, %ymm0, %ymm0
        testq   %r11, %r11
        je      .Lz_tail
.Lz_vec:
        vmovupd %ymm0, (%rsi,%rax)
        addq    $32, %rax
        cmpq    %r11, %rax
        jne     .Lz_vec
.Lz_tail:
        cmpq    %r10, %rax
        je      .Lcol
.Lz_tloop:
        movq    $0, (%rsi,%rax)             /* store +0.0                   */
        addq    $8, %rax
        cmpq    %r10, %rax
        jne     .Lz_tloop

        .p2align 4
.Lcol:
        vbroadcastsd (%rdi), %ymm15         /* ymm15 = w[j]                 */
        vpxor   %ymm3, %ymm3, %ymm3         /* h[j] lane accumulators       */
        vpxor   %ymm6, %ymm6, %ymm6         /* h[j] scalar tail accumulator */
        xorl    %eax, %eax
        testq   %r11, %r11
        je      .Ltail

        .p2align 4
.Lvec:
        vmovupd (%rdx,%rax), %ymm0          /* 4 column elements            */
        vmovupd (%rsi,%rax), %ymm1          /* 4 g elements                 */
        vmulpd  %ymm0, %ymm15, %ymm4        /* m * w[j]                     */
        vaddpd  %ymm4, %ymm1, %ymm1         /* g += m * w[j]                */
        vmovupd %ymm1, (%rsi,%rax)
        vmovupd (%r9,%rax), %ymm2           /* 4 z elements                 */
        vmulpd  %ymm2, %ymm0, %ymm4         /* m * z                        */
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $32, %rax
        cmpq    %r11, %rax
        jne     .Lvec

.Ltail:
        cmpq    %r10, %rax
        je      .Lreduce
.Ltloop:
        vmovsd  (%rdx,%rax), %xmm0          /* one column element           */
        vmovsd  (%rsi,%rax), %xmm1          /* one g element                */
        vmulsd  %xmm0, %xmm15, %xmm4        /* m * w[j]                     */
        vaddsd  %xmm4, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi,%rax)
        vmovsd  (%r9,%rax), %xmm2           /* one z element                */
        vmulsd  %xmm2, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6
        addq    $8, %rax
        cmpq    %r10, %rax
        jne     .Ltloop

.Lreduce:
        /* horizontaly sum the 4 lanes of ymm3, then add the scalar tail     */
        vextractf128 $1, %ymm3, %xmm4       /* xmm4 = [acc2 acc3]           */
        vaddpd  %xmm4, %xmm3, %xmm3         /* lane0 = acc0+acc2            */
        vunpckhpd %xmm3, %xmm3, %xmm4       /* xmm4 lane0 = acc1+acc3       */
        vaddsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm6, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8)                /* h[j]                         */

        addq    $8, %rdi                    /* w++                          */
        addq    $8, %r8                     /* h++                          */
        addq    %r10, %rdx                  /* M += rows                    */
        decq    %rcx
        jnz     .Lcol

        vzeroupper
        ret
        .size   fwd_bwd_apply, .-fwd_bwd_apply

        .section        .note.GNU-stack,"",@progbits
