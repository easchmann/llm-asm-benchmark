/* call-id: 268452 */
/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 *   tmp = A x          (length m)
 *   y   = A^T (A x)    (length n)
 *
 * A is m x n in row-major order: A(i,j) = A[i*n + j].
 *
 * Method
 * ------
 *   y[] = 0
 *   for i in 0..m-1:
 *       s = dot(A[i][:], x[:])      <- vectorized reduction over j
 *       tmp[i] = s
 *       y[:] += s * A[i][:]         <- vectorized axpy over j
 *
 * Both phases for row i run back-to-back, so the row is read from L1
 * the second time.  The dot product uses four independent accumulators
 * (16 doubles per iteration) to cover vaddpd latency; the axpy uses two.
 *
 * SysV AMD64:  %rdi=m  %rsi=n  %rdx=A  %rcx=x  %r8=y  %r9=tmp
 * Instruction set: SSE2 + AVX + AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4

atax:
        .cfi_startproc
        pushq   %rbx
        .cfi_def_cfa_offset 16
        .cfi_offset %rbx, -16
        pushq   %rbp
        .cfi_def_cfa_offset 24
        .cfi_offset %rbp, -24

        /* m < 1 or n < 1 cannot happen per the contract, but guard anyway
           so that a zero/negative count never runs a loop body.          */
        testq   %rsi, %rsi
        jle     .Ldone
        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rsi, %rbx
        andq    $-16, %rbx              /* rbx = n & ~15 : 16-wide bound   */
        movq    %rsi, %rbp
        andq    $-4,  %rbp              /* rbp = n & ~3  :  4-wide bound   */

/* ================================================================== */
/*  y[0 .. n-1] = 0                                                   */
/* ================================================================== */
        vxorpd  %xmm0, %xmm0, %xmm0
        xorl    %eax, %eax              /* j = 0 */
        testq   %rbp, %rbp
        je      .Lzero_tail

        .p2align 4
.Lzero_vec:
        vmovupd %ymm0, (%r8,%rax,8)
        addq    $4, %rax
        cmpq    %rbp, %rax
        jb      .Lzero_vec

.Lzero_tail:
        cmpq    %rsi, %rax
        jae     .Lrows
        .p2align 4
.Lzero_tail_loop:
        vmovsd  %xmm0, (%r8,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lzero_tail_loop

/* ================================================================== */
/*  row loop                                                          */
/*    %rdx walks A one row (n*8 bytes) at a time                      */
/*    %r10 counts rows                                                */
/* ================================================================== */
.Lrows:
        xorl    %r10d, %r10d            /* i = 0 */

        .p2align 4
.Lrow_loop:

/* ------------------------------------------------------------------ */
/*  phase 1:  s = sum_j A[i][j] * x[j]                                */
/* ------------------------------------------------------------------ */
        vxorpd  %xmm4, %xmm4, %xmm4     /* ymm4 = acc0 */
        vxorpd  %xmm5, %xmm5, %xmm5     /* ymm5 = acc1 */
        vxorpd  %xmm6, %xmm6, %xmm6     /* ymm6 = acc2 */
        vxorpd  %xmm7, %xmm7, %xmm7     /* ymm7 = acc3 */
        xorl    %eax, %eax              /* j = 0 */

        testq   %rbx, %rbx
        je      .Ldot4

        .p2align 4
.Ldot16:
        vmovupd   (%rdx,%rax,8), %ymm8
        vmovupd 32(%rdx,%rax,8), %ymm9
        vmovupd 64(%rdx,%rax,8), %ymm10
        vmovupd 96(%rdx,%rax,8), %ymm11
        vmulpd    (%rcx,%rax,8), %ymm8,  %ymm8
        vmulpd  32(%rcx,%rax,8), %ymm9,  %ymm9
        vmulpd  64(%rcx,%rax,8), %ymm10, %ymm10
        vmulpd  96(%rcx,%rax,8), %ymm11, %ymm11
        vaddpd  %ymm8,  %ymm4, %ymm4
        vaddpd  %ymm9,  %ymm5, %ymm5
        vaddpd  %ymm10, %ymm6, %ymm6
        vaddpd  %ymm11, %ymm7, %ymm7
        addq    $16, %rax
        cmpq    %rbx, %rax
        jb      .Ldot16

.Ldot4:
        /* fold the four accumulators down to one */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4

        cmpq    %rbp, %rax
        jae     .Ldot_hsum

        .p2align 4
.Ldot4_loop:
        vmovupd (%rdx,%rax,8), %ymm8
        vmulpd  (%rcx,%rax,8), %ymm8, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4
        addq    $4, %rax
        cmpq    %rbp, %rax
        jb      .Ldot4_loop

.Ldot_hsum:
        /* horizontal sum of ymm4 into xmm4 */
        vextractf128 $1, %ymm4, %xmm8
        vaddpd  %xmm8, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm8
        vaddsd  %xmm8, %xmm4, %xmm4

        /* scalar remainder: j = n&~3 .. n-1 */
        cmpq    %rsi, %rax
        jae     .Ldot_done
        .p2align 4
.Ldot_tail_loop:
        vmovsd  (%rdx,%rax,8), %xmm8
        vmulsd  (%rcx,%rax,8), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm4, %xmm4
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Ldot_tail_loop

.Ldot_done:
        vmovsd  %xmm4, (%r9,%r10,8)     /* tmp[i] = s */

/* ------------------------------------------------------------------ */
/*  phase 2:  y[j] += s * A[i][j]                                     */
/* ------------------------------------------------------------------ */
        vbroadcastsd %xmm4, %ymm3       /* ymm3 = { s, s, s, s } */
        xorl    %eax, %eax

        movq    %rsi, %r11
        andq    $-8, %r11               /* 8-wide bound for the axpy */
        je      .Laxpy4

        .p2align 4
.Laxpy8:
        vmovupd   (%rdx,%rax,8), %ymm8
        vmovupd 32(%rdx,%rax,8), %ymm9
        vmulpd  %ymm3, %ymm8, %ymm8
        vmulpd  %ymm3, %ymm9, %ymm9
        vaddpd    (%r8,%rax,8), %ymm8, %ymm8
        vaddpd  32(%r8,%rax,8), %ymm9, %ymm9
        vmovupd %ymm8,   (%r8,%rax,8)
        vmovupd %ymm9, 32(%r8,%rax,8)
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      .Laxpy8

.Laxpy4:
        cmpq    %rbp, %rax
        jae     .Laxpy_tail

        .p2align 4
.Laxpy4_loop:
        vmovupd (%rdx,%rax,8), %ymm8
        vmulpd  %ymm3, %ymm8, %ymm8
        vaddpd  (%r8,%rax,8), %ymm8, %ymm8
        vmovupd %ymm8, (%r8,%rax,8)
        addq    $4, %rax
        cmpq    %rbp, %rax
        jb      .Laxpy4_loop

.Laxpy_tail:
        cmpq    %rsi, %rax
        jae     .Lrow_next
        .p2align 4
.Laxpy_tail_loop:
        vmovsd  (%rdx,%rax,8), %xmm8
        vmulsd  %xmm4, %xmm8, %xmm8
        vaddsd  (%r8,%rax,8), %xmm8, %xmm8
        vmovsd  %xmm8, (%r8,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Laxpy_tail_loop

.Lrow_next:
        leaq    (%rdx,%rsi,8), %rdx     /* A += n  (next row) */
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Lrow_loop

.Ldone:
        vzeroupper
        popq    %rbp
        .cfi_def_cfa_offset 16
        popq    %rbx
        .cfi_def_cfa_offset 8
        ret
        .cfi_endproc
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
