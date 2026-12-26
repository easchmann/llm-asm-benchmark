/* atax.S — y = A^T (A x)
 *
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp);
 *
 * System V AMD64:  m=rdi  n=rsi  A=rdx  x=rcx  y=r8  tmp=r9
 *
 * A is an m x n row-major matrix (element (i,j) = A[i*n + j]).
 * Computes tmp = A*x, then y = A^T * tmp.
 *
 * Only caller-saved registers are used (rdi, rsi, rdx, rcx, r8, r9, r10, r11,
 * ymm0-ymm5); nothing is pushed and the stack is never touched.
 * AVX (256-bit = 4 doubles) for the vector loops, AVX scalar for the tails.
 * All loads/stores use the unaligned forms, since the arrays are only
 * guaranteed to be 8-byte aligned.
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        vpxor   %ymm0, %ymm0, %ymm0          /* zeroed vector, used for clearing y */

        /* r11 = n & ~3 : number of columns covered by the 4-wide loops */
        mov     %rsi, %r11
        and     $-4, %r11

        /* ---------------- y := 0 (n doubles) ---------------- */
        xor     %r10, %r10
        cmp     %r11, %r10
        jae     .Lclr_scalar
.Lclr_vec:
        vmovupd %ymm0, (%r8,%r10,8)          /* y[j..j+3] = 0 */
        add     $4, %r10
        cmp     %r11, %r10
        jb      .Lclr_vec
.Lclr_scalar:
        cmp     %rsi, %r10
        jae     .Lclr_done
.Lclr_sloop:
        vmovsd  %xmm0, (%r8,%r10,8)          /* y[j] = 0 */
        inc     %r10
        cmp     %rsi, %r10
        jb      .Lclr_sloop
.Lclr_done:

        test    %rdi, %rdi
        jle     .Ldone                       /* m >= 1 normally, but stay safe */

        /* ================ row loop: i = 0 .. m-1 ================== */
.Lrow:
        /* ---- s = sum_j A[i][j] * x[j] ---- */
        vxorpd  %ymm1, %ymm1, %ymm1          /* 4-lane accumulator */
        vxorpd  %ymm2, %ymm2, %ymm2          /* scalar accumulator */
        xor     %r10, %r10

        cmp     %r11, %r10
        jae     .Ldot_scalar
.Ldot_vec:
        vmovupd (%rdx,%r10,8), %ymm3         /* A[i][j..j+3] */
        vmovupd (%rcx,%r10,8), %ymm4         /* x[j..j+3] */
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        add     $4, %r10
        cmp     %r11, %r10
        jb      .Ldot_vec

        /* horizontal sum of ymm1 into xmm2 (zeroed above) */
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1          /* (l0+l2, l1+l3) */
        vpermilpd $1, %xmm1, %xmm3           /* (l1+l3, l0+l2) */
        vaddsd  %xmm3, %xmm1, %xmm2          /* l0+l2+l1+l3 */

.Ldot_scalar:
        cmp     %rsi, %r10
        jae     .Ldot_done
.Ldot_sloop:
        vmovsd  (%rdx,%r10,8), %xmm3
        vmulsd  (%rcx,%r10,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        inc     %r10
        cmp     %rsi, %r10
        jb      .Ldot_sloop
.Ldot_done:
        vmovsd  %xmm2, (%r9)                 /* tmp[i] = s */
        vbroadcastsd (%r9), %ymm3            /* ymm3 = s in all 4 lanes */

        /* ---- y[j] += A[i][j] * s, for j = 0 .. n-1 ---- */
        xor     %r10, %r10
        cmp     %r11, %r10
        jae     .Lupd_scalar
.Lupd_vec:
        vmovupd (%rdx,%r10,8), %ymm4         /* A[i][j..j+3] */
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  (%r8,%r10,8), %ymm4, %ymm5   /* y[j..j+3] += ... */
        vmovupd %ymm5, (%r8,%r10,8)
        add     $4, %r10
        cmp     %r11, %r10
        jb      .Lupd_vec

.Lupd_scalar:
        cmp     %rsi, %r10
        jae     .Lrow_next
.Lupd_sloop:
        vmovsd  (%rdx,%r10,8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  (%r8,%r10,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r8,%r10,8)
        inc     %r10
        cmp     %rsi, %r10
        jb      .Lupd_sloop

.Lrow_next:
        lea     (%rdx,%rsi,8), %rdx          /* next row of A: += 8*n */
        add     $8, %r9                      /* next tmp element */
        dec     %rdi                         /* one row done */
        jg      .Lrow                        /* loop while rdi > 0   <-- FIX */

        /* =================== done =================== */
.Ldone:
        vzeroupper
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
