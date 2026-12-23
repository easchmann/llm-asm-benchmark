/*
 * trmv — lower triangular matrix-vector product, double precision, row-major.
 *
 *   void trmv(long n, const double *L, const double *x, double *y)
 *
 *   for (i = 0; i < n; i++) {
 *       y[i] = 0.0;
 *       for (j = 0; j <= i; j++)
 *           y[i] += L[i*n + j] * x[j];
 *   }
 *
 * Only the entries with j <= i of each row are read; everything above the
 * diagonal is ignored.  Each row i is a dot product of the leading i+1
 * entries of row i with x[0..i], computed with 256-bit AVX:
 *   - an 8-wide main loop (two independent 4-lane accumulators),
 *   - one 4-wide cleanup chunk,
 *   - a scalar tail for the remaining 0..3 elements,
 * followed by a horizontal reduction and a store to y[i].
 *
 * System V AMD64, GNU as, AT&T syntax:
 *   %rdi = n, %rsi = L, %rdx = x, %rcx = y
 * Clobbers: rax, rcx, rsi, rdi, r8-r11, xmm0-xmm5 (all caller-saved).
 */

    .text
    .globl  trmv
    .type   trmv, @function
    .p2align 4
trmv:
    /* %r9  = current row base (L + i*n doubles), starts at L      */
    /* %r8  = i (row index)                                        */
    /* %rdx = x (kept unchanged)                                   */
    /* %rcx = current y element (y + i*8)                          */
    /* %rdi = n (kept: row stride in elements and loop bound)      */
    mov     %rsi, %r9
    xor     %r8d, %r8d                  /* i = 0 */

    .p2align 4
.Lrow:
    cmp     %r8, %rdi                   /* i < n ? */
    jle     .Ldone
    lea     1(%r8), %r10                /* %r10 = m = i + 1 (row length) */

    /* ---- zero the accumulators for this row ---- */
    vxorpd  %xmm0, %xmm0, %xmm0         /* vector accumulator, lanes 0-3 */
    vxorpd  %xmm4, %xmm4, %xmm4         /* second stream, lanes 0-3      */
    vxorpd  %xmm5, %xmm5, %xmm5         /* scalar-tail accumulator       */

    /* ---- number of elements handled by the 8-wide loop ---- */
    mov     %r10, %r11
    and     $-8, %r11                   /* %r11 = m & ~7 */
    xor     %eax, %eax                  /* j = 0 */

    .p2align 4
.Lv8:
    cmp     %r11, %rax
    jae     .Lfour
    vmovupd (%r9,%rax,8), %ymm1         /* L[i][j .. j+3]     */
    vmovupd (%rdx,%rax,8), %ymm2        /* x[j .. j+3]        */
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd 32(%r9,%rax,8), %ymm1       /* L[i][j+4 .. j+7]   */
    vmovupd 32(%rdx,%rax,8), %ymm2      /* x[j+4 .. j+7]      */
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    add     $8, %rax
    jmp     .Lv8

.Lfour:
    mov     %r10, %r11                  /* bound for one 4-wide chunk */
    and     $-4, %r11                   /* %r11 = m & ~3 */
.Lv4:
    cmp     %r11, %rax
    jae     .Ltail
    vmovupd (%r9,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $4, %rax
    jmp     .Lv4

.Ltail:
    cmp     %r10, %rax
    jae     .Lhsum
    vmovsd  (%r9,%rax,8), %xmm1         /* L[i][j] */
    vmovsd  (%rdx,%rax,8), %xmm2        /* x[j]    */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    inc     %rax
    jmp     .Ltail

.Lhsum:
    /* merge the two 4-lane streams and reduce horizontally */
    vaddpd  %ymm4, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0         /* [s0+s2, s1+s3]      */
    vhaddpd %xmm0, %xmm0, %xmm0         /* both lanes = total  */
    /* add the scalar-tail partial sum and store y[i] */
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)

    /* ---- advance to the next row ---- */
    inc     %r8                         /* i++ */
    add     $8, %rcx                    /* next y element */
    lea     (%r9,%rdi,8), %r9           /* row base += n doubles */
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
