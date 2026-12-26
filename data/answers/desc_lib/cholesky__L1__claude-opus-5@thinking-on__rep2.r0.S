/* cholesky: in-place Cholesky factorization (lower triangular, row-major)
 *
 *   long cholesky(long n, double *A)
 *     rdi = n, rsi = A
 *   returns 0 on success, j+1 if column j has a non-positive pivot.
 *
 * x86-64 System V, AVX/AVX2 (no AVX-512, no FMA), GNU as / AT&T syntax.
 */

        .text
        .globl  cholesky
        .type   cholesky, @function

/* ---------------------------------------------------------------------------
 * DOT1:  xmm0 = sum_{k=0}^{rcx-1} a[k]*b[k]
 *        in : rax = a, rdx = b, rcx = len
 *        clobbers: r11, r13, ymm0..ymm6
 * ------------------------------------------------------------------------- */
.macro  DOT1
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        xorl    %r11d, %r11d
        movq    %rcx, %r13
        andq    $-8, %r13
        je      2f
1:
        vmovupd (%rax,%r11,8), %ymm3
        vmovupd (%rdx,%r11,8), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd 32(%rax,%r11,8), %ymm5
        vmovupd 32(%rdx,%r11,8), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        addq    $8, %r11
        cmpq    %r13, %r11
        jb      1b
2:
        vaddpd  %ymm2, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm0
3:
        cmpq    %rcx, %r11
        jae     4f
        vmovsd  (%rax,%r11,8), %xmm3
        vmulsd  (%rdx,%r11,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        incq    %r11
        jmp     3b
4:
.endm

/* ---------------------------------------------------------------------------
 * DOT4:  four dot products of rows (rax, rax+r8, rax+2*r8, rax+3*r8) with rdx
 *        in : rax = first row, r8 = row stride (bytes), rdx = b, rcx = len
 *        out: xmm8, xmm9, xmm10, xmm11   (scalar results)
 *             r14 = rax+r8, r15 = rax+2*r8, rbp = rax+3*r8
 *        clobbers: r11, r13, ymm0..ymm7
 * ------------------------------------------------------------------------- */
.macro  DOT4
        leaq    (%rax,%r8), %r14
        leaq    (%r14,%r8), %r15
        leaq    (%r15,%r8), %rbp
        vxorpd  %xmm4, %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5
        vxorpd  %xmm6, %xmm6, %xmm6
        vxorpd  %xmm7, %xmm7, %xmm7
        xorl    %r11d, %r11d
        movq    %rcx, %r13
        andq    $-4, %r13
        je      2f
1:
        vmovupd (%rdx,%r11,8), %ymm0
        vmovupd (%rax,%r11,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm4, %ymm4
        vmovupd (%r14,%r11,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        vmovupd (%r15,%r11,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm6, %ymm6
        vmovupd (%rbp,%r11,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm7, %ymm7
        addq    $4, %r11
        cmpq    %r13, %r11
        jb      1b
2:
        /* horizontal reduction of the four accumulators */
        vhaddpd %ymm5, %ymm4, %ymm0          /* {a01,b01,a23,b23} */
        vhaddpd %ymm7, %ymm6, %ymm1          /* {c01,d01,c23,d23} */
        vperm2f128 $0x20, %ymm1, %ymm0, %ymm2
        vperm2f128 $0x31, %ymm1, %ymm0, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm0          /* {a,b,c,d} */
        vmovapd %xmm0, %xmm8
        vunpckhpd %xmm0, %xmm0, %xmm9
        vextractf128 $1, %ymm0, %xmm1
        vmovapd %xmm1, %xmm10
        vunpckhpd %xmm1, %xmm1, %xmm11
        /* scalar tail */
3:
        cmpq    %rcx, %r11
        jae     4f
        vmovsd  (%rdx,%r11,8), %xmm0
        vmovsd  (%rax,%r11,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm8, %xmm8
        vmovsd  (%r14,%r11,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm9, %xmm9
        vmovsd  (%r15,%r11,8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm10, %xmm10
        vmovsd  (%rbp,%r11,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm11, %xmm11
        incq    %r11
        jmp     3b
4:
.endm

/* ------------------------------------------------------------------------- */
cholesky:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Lsuccess               /* n < 1 should not happen; be safe */

        movq    %rdi, %r8
        shlq    $3, %r8                 /* r8 = row stride in bytes */
        xorl    %ebx, %ebx              /* j = 0 */
        movq    %rsi, %r9               /* r9 = &A[j][0] */

.Louter:
        /* ---- pivot: d = A[j][j] - sum_{k<j} A[j][k]^2 ---- */
        movq    %rbx, %rcx
        movq    %r9, %rax
        movq    %r9, %rdx
        DOT1
        vmovsd  (%r9,%rbx,8), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1     /* d */
        vxorpd  %xmm2, %xmm2, %xmm2
        vcomisd %xmm2, %xmm1            /* compare d with 0.0 */
        ja      .Lpivot_ok

        /* d <= 0 or NaN -> return j+1 */
        leaq    1(%rbx), %rax
        jmp     .Ldone

.Lpivot_ok:
        vsqrtsd %xmm1, %xmm1, %xmm12    /* s = sqrt(d)  (kept in xmm12) */
        vmovsd  %xmm12, (%r9,%rbx,8)

        /* ---- column update for rows i = j+1 .. n-1 ---- */
        leaq    1(%rbx), %r12           /* i */
        cmpq    %rdi, %r12
        jae     .Lnextj
        movq    %r9, %r10
        addq    %r8, %r10               /* r10 = &A[i][0] */

.Lrow4:
        leaq    3(%r12), %rax
        cmpq    %rdi, %rax
        jae     .Lrow1

        movq    %r10, %rax
        movq    %r9, %rdx
        movq    %rbx, %rcx
        DOT4

        vmovsd  (%rax,%rbx,8), %xmm0
        vsubsd  %xmm8, %xmm0, %xmm0
        vdivsd  %xmm12, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax,%rbx,8)

        vmovsd  (%r14,%rbx,8), %xmm1
        vsubsd  %xmm9, %xmm1, %xmm1
        vdivsd  %xmm12, %xmm1, %xmm1
        vmovsd  %xmm1, (%r14,%rbx,8)

        vmovsd  (%r15,%rbx,8), %xmm2
        vsubsd  %xmm10, %xmm2, %xmm2
        vdivsd  %xmm12, %xmm2, %xmm2
        vmovsd  %xmm2, (%r15,%rbx,8)

        vmovsd  (%rbp,%rbx,8), %xmm3
        vsubsd  %xmm11, %xmm3, %xmm3
        vdivsd  %xmm12, %xmm3, %xmm3
        vmovsd  %xmm3, (%rbp,%rbx,8)

        addq    $4, %r12
        leaq    (%rbp,%r8), %r10
        jmp     .Lrow4

.Lrow1:
        cmpq    %rdi, %r12
        jae     .Lnextj
        movq    %r10, %rax
        movq    %r9, %rdx
        movq    %rbx, %rcx
        DOT1
        vmovsd  (%r10,%rbx,8), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vdivsd  %xmm12, %xmm1, %xmm1
        vmovsd  %xmm1, (%r10,%rbx,8)
        incq    %r12
        addq    %r8, %r10
        jmp     .Lrow1

.Lnextj:
        incq    %rbx
        addq    %r8, %r9
        cmpq    %rdi, %rbx
        jb      .Louter

.Lsuccess:
        xorl    %eax, %eax

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
