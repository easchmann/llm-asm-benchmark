    .text
    .globl atax
    .type atax, @function
atax:
    /* System V args: rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp */
    /* Only caller-saved registers are used; no stack access at all.       */

    movq    %rsi, %r11
    andq    $-4, %r11                  /* r11 = n & ~3 (end of vector part) */

    /* ---------------- clear y (its initial contents are undefined) ------- */
    xorq    %r10, %r10                 /* j = 0 */
    vxorpd  %ymm4, %ymm4, %ymm4        /* zero vector (also zero scalars)   */
.Lclr_vec:
    cmpq    %r11, %r10
    jge     .Lclr_vec_end
    vmovupd %ymm4, (%r8,%r10,8)        /* y[j..j+3] = 0 */
    addq    $4, %r10
    jmp     .Lclr_vec
.Lclr_vec_end:

.Lclr_sca:
    cmpq    %rsi, %r10
    jge     .Lclr_sca_end
    vmovsd  %xmm4, (%r8,%r10,8)        /* y[j] = 0 */
    addq    $1, %r10
    jmp     .Lclr_sca
.Lclr_sca_end:

    /* ---------------- row loop : i = 0 .. m-1 --------------------------- */
.Lrow:
    testq   %rdi, %rdi
    jle     .Ldone

    /* ---- s = A[i] . x  (dot product) ---- */
    xorq    %r10, %r10                 /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0        /* 4 partial sums                    */
.Ldot_vec:
    cmpq    %r11, %r10
    jge     .Ldot_vec_end
    vmovupd (%rdx,%r10,8), %ymm1       /* A[i][j..j+3] */
    vmovupd (%rcx,%r10,8), %ymm2       /* x[j..j+3]    */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_vec_end:

    /* horizontal reduction of the 4 lanes into xmm0[0] */
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0        /* [a0+a2, a1+a3] */
    vunpckhpd %xmm0, %xmm0, %xmm3      /* [a1+a3, a1+a3] */
    vaddsd  %xmm3, %xmm0, %xmm0        /* xmm0[0] = sum of 4 lanes */

.Ldot_sca:
    cmpq    %rsi, %r10
    jge     .Ldot_sca_end
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r10
    jmp     .Ldot_sca
.Ldot_sca_end:

    vmovsd  %xmm0, (%r9)               /* tmp[i] = s */
    vbroadcastsd (%r9), %ymm5          /* ymm5 = [s s s s] */

    /* ---- y += A[i] * s ---- */
    xorq    %r10, %r10                 /* j = 0 */
.Ly_vec:
    cmpq    %r11, %r10
    jge     .Ly_vec_end
    vmovupd (%rdx,%r10,8), %ymm1       /* A[i][j..j+3] */
    vmulpd  %ymm5, %ymm1, %ymm1
    vmovupd (%r8,%r10,8), %ymm2        /* y[j..j+3] */
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Ly_vec
.Ly_vec_end:

.Ly_sca:
    cmpq    %rsi, %r10
    jge     .Ly_sca_end
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vmovsd  (%r8,%r10,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r10,8)
    addq    $1, %r10
    jmp     .Ly_sca
.Ly_sca_end:

    /* next row */
    leaq    (%rdx,%rsi,8), %rdx        /* rdx += 8*n  (next row of A) */
    addq    $8, %r9                    /* next tmp[i]                */
    decq    %rdi
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret
    .size atax, .-atax
