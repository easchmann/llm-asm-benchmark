/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *   for (i = 0; i < m; i++) s[i] = 0.0;
 *   for (i = 0; i < n; i++) {
 *       q[i] = 0.0;
 *       for (j = 0; j < m; j++) {
 *           s[j] = s[j] + r[i] * A[i*m + j];
 *           q[i] = q[i] + A[i*m + j] * p[j];
 *       }
 *   }
 *
 * A is n x m row-major.  Args (SysV): rdi=m rsi=n rdx=A rcx=s r8=q r9=p,
 * r = 7th argument at 8(%rsp).
 *
 * Key AVX pitfall handled here: VEX-encoded 128-bit instructions
 * (vaddsd/vmulsd/vmovsd ... with an XMM destination) ZERO bits 128..255
 * of the YMM destination register.  The scalar tail therefore accumulates
 * its q contributions in a separate XMM register (xmm6) instead of into
 * the low lane of the 256-bit lane accumulator (ymm3), whose upper lanes
 * would otherwise be destroyed before the horizontal reduction.
 *
 * Uses only AVX (no AVX-512, no AVX2-dependent forms of the used instrs,
 * no calls, no callee-saved registers touched).
 */

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    movq    8(%rsp), %r10           /* %r10 -> r[] (7th argument, on stack) */

    movq    %rdi, %r11
    andq    $-4, %r11               /* %r11 = m4 = m & ~3 */

    /* ---------------- zero s[0 .. m-1] ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = +0.0 */
    xorl    %eax, %eax
    cmpq    %r11, %rax
    jae     .Lz_tail
.Lz_vec:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lz_vec
.Lz_tail:
    cmpq    %rdi, %rax
    jae     .Lz_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lz_tail
.Lz_done:

    testq   %rsi, %rsi
    je      .Ldone

    /* ---------------- main loop: one row per iteration ---------------- */
    .p2align 5
.Lrow:
    vbroadcastsd (%r10), %ymm0      /* all lanes = r[i] */
    vxorpd  %ymm3, %ymm3, %ymm3     /* q lane accumulator, S0..S3 = 0 */
    vxorpd  %xmm6, %xmm6, %xmm6     /* q scalar accumulator for the tail */
    xorl    %eax, %eax              /* j = 0 */
    cmpq    %r11, %rax
    jae     .Ltail

    .p2align 5
.Linner:
    vmovupd (%rdx,%rax,8), %ymm1    /* A[i*m+j .. j+3] */
    vmulpd  %ymm0, %ymm1, %ymm4     /* r[i] * A */
    vmovupd (%rcx,%rax,8), %ymm5    /* s[j .. j+3] */
    vaddpd  %ymm4, %ymm5, %ymm5     /* s + r*A (same two ops as scalar) */
    vmovupd %ymm5, (%rcx,%rax,8)    /* s[j..j+3] += r[i]*A */
    vmovupd (%r9,%rax,8), %ymm2     /* p[j .. j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2     /* A * p */
    vaddpd  %ymm2, %ymm3, %ymm3     /* qacc lanes += A*p */
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Linner

    .p2align 4
.Ltail:
    cmpq    %rdi, %rax
    jae     .Lqstore
    vmovsd  (%rdx,%rax,8), %xmm1    /* a = A[i*m+j] */
    vmulsd  %xmm0, %xmm1, %xmm4     /* r[i]*a */
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4 /* + s[j] */
    vmovsd  %xmm4, (%rcx,%rax,8)    /* s[j] += r[i]*a */
    vmulsd  (%r9,%rax,8), %xmm1, %xmm2 /* a*p[j] */
    vaddsd  %xmm2, %xmm6, %xmm6     /* qtail += a*p[j] (separate register:
                                       writing xmm3/xmm4 here is fine, but it
                                       must never target ymm3, whose upper
                                       lanes still hold S2/S3) */
    incq    %rax
    jmp     .Ltail

.Lqstore:
    /* horizontal reduction of %ymm3 -> q[i], then add the tail sum */
    vextractf128 $1, %ymm3, %xmm4   /* {S2, S3}  (reads full ymm3 first) */
    vaddpd  %xmm4, %xmm3, %xmm4     /* {S0+S2, S1+S3} */
    vhaddpd %xmm4, %xmm4, %xmm4     /* lane0 = S0+S1+S2+S3 */
    vaddsd  %xmm6, %xmm4, %xmm4     /* + tail contributions */
    vmovsd  %xmm4, (%r8)            /* q[i] */

    addq    $8, %r8                 /* next q slot */
    addq    $8, %r10                /* next r element */
    leaq    (%rdx,%rdi,8), %rdx     /* advance A to next row */
    decq    %rsi
    jnz     .Lrow

.Ldone:
    vzeroupper
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
