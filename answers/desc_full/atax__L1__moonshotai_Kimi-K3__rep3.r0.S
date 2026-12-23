/* void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V AMD64 argument registers:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * register use inside:
 *   rax = chunk counter, r10 = row index i, r11 = column index j
 *   xmm0/ymm0 = t (row dot product), ymm1 = broadcast t,
 *   xmm/ymm1..3 = temporaries
 *
 * Only caller-saved registers are used, so no stack frame is needed.
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        /* ---- y[0..n) = 0 ---- */
        xor     %r10d, %r10d            # j = 0
        vxorpd  %ymm0, %ymm0, %ymm0     # zero
        mov     %rsi, %rax
        shr     $2, %rax                # number of 4-double chunks
        jz      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%r8,%r10,8)
        add     $4, %r10
        dec     %rax
        jnz     .Lzero_vec
.Lzero_tail:
        mov     %rsi, %r11
        and     $3, %r11                # leftover elements (n % 4)
        jz      .Lzero_done
.Lzero_sc:
        vmovsd  %xmm0, (%r8,%r10,8)
        inc     %r10
        dec     %r11
        jnz     .Lzero_sc
.Lzero_done:

        /* ---- for each row i of A ---- */
        xor     %r10d, %r10d            # i = 0
.Lrow:
        /* t = sum_{j=0}^{n-1} A[i*n+j] * x[j]
         * evaluated strictly left to right, matching the C code */
        vxorpd  %xmm0, %xmm0, %xmm0     # t = 0.0
        xor     %r11d, %r11d            # j = 0 (n >= 1, so enter loop)
.Ldot:
        vmovsd  (%rdx,%r11,8), %xmm1    # A[i*n+j]
        vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     # t += A[i*n+j] * x[j]
        inc     %r11
        cmp     %rsi, %r11
        jb      .Ldot

        /* tmp[i] = t */
        vmovsd  %xmm0, (%r9,%r10,8)
        vbroadcastsd %xmm0, %ymm1       # ymm1 = {t, t, t, t}

        /* y[j] += A[i*n+j] * t for all j */
        xor     %r11d, %r11d            # j = 0
        mov     %rsi, %rax
        shr     $2, %rax                # 4-wide chunks
        jz      .Lupd_tail
.Lupd_vec:
        vmovupd (%rdx,%r11,8), %ymm2    # A row chunk
        vmulpd  %ymm1, %ymm2, %ymm2     # A[..] * t
        vmovupd (%r8,%r11,8), %ymm3     # y chunk
        vaddpd  %ymm3, %ymm2, %ymm2     # y + A*t
        vmovupd %ymm2, (%r8,%r11,8)
        add     $4, %r11
        dec     %rax
        jnz     .Lupd_vec
.Lupd_tail:
        mov     %rsi, %rax
        and     $3, %rax                # leftover elements
        jz      .Lupd_done
.Lupd_sc:
        vmovsd  (%rdx,%r11,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  (%r8,%r11,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%r11,8)
        inc     %r11
        dec     %rax
        jnz     .Lupd_sc
.Lupd_done:

        lea     (%rdx,%rsi,8), %rdx     # A += n (next row)
        inc     %r10
        cmp     %rdi, %r10
        jb      .Lrow

        vzeroupper
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
