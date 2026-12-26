/*
 *  void bicg(long m, long n, const double *A, double *s, double *q,
 *            const double *p, const double *r);
 *
 *  A is an n x m matrix, row-major:  A(i,j) = A[i*m + j].
 *  s and p hold m doubles, q and r hold n doubles.
 *
 *      s[] = 0
 *      for i = 0 .. n-1:
 *          q[i] = sum_j A[i][j] * p[j]
 *          for j = 0 .. m-1:  s[j] += r[i] * A[i][j]
 *
 *  System V AMD64 ABI, GNU assembler, AT&T syntax.  Leaf routine:
 *  only caller-saved registers are used, rsp is never modified, so the
 *  7th argument stays at 8(%rsp).
 *
 *  Register allocation
 *      rax = m                        (invariant)
 *      rdx = p                        (invariant)
 *      rcx = s                        (invariant)
 *      rsi = number of rows left
 *      rdi = running pointer into r
 *      r8  = running pointer into q
 *      r9  = running pointer into A (= base of the current row)
 *      r10 = column index / counter   j
 *      r11 = scratch
 *
 *  For each row the first (m & 7) columns are done with scalar code and the
 *  rest is done 8 columns (two ymm registers) at a time, using one vector of
 *  A for both the q[i] dot product and the s[] update.
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        .cfi_startproc

        movq    %rdi, %rax              /* rax = m                */
        movq    8(%rsp), %rdi           /* rdi = r (running)      */
        movq    %rdx, %r9               /* r9  = A (running)      */

        /* ---------------- s[j] = 0 for all j ------------------- */
        movq    %rcx, %r11              /* running pointer into s */
        movq    %rax, %r10
        shrq    $2, %r10                /* number of 4-wide blocks */
        vpxor   %ymm1, %ymm1, %ymm1
        testq   %r10, %r10
        jz      .Ls_rem
.Ls_vec:
        vmovupd %ymm1, (%r11)
        addq    $32, %r11
        decq    %r10
        jnz     .Ls_vec
.Ls_rem:
        movq    %rax, %r10
        andq    $3, %r10                /* m % 4 leftovers */
        jz      .Ls_done
.Ls_tail:
        movq    $0, (%r11)
        addq    $8, %r11
        decq    %r10
        jnz     .Ls_tail
.Ls_done:

        /* ---------------- loop over the rows ------------------- */
.Lrow:
        xorl    %r10d, %r10d            /* j = 0 */
        movq    %rax, %r11
        andq    $7, %r11                /* columns handled scalar: m & 7 */
        vbroadcastsd (%rdi), %ymm4      /* ymm4 = r[i] (4 copies)  */
        vxorpd  %ymm5, %ymm5, %ymm5     /* dot accumulators        */
        vxorpd  %ymm6, %ymm6, %ymm6

        testq   %r11, %r11
        jz      .Lvec

        /* scalar prologue (< 8 columns), result goes to lane 0 of ymm5 */
.Lpre:
        vmovsd  (%r9,%r10,8), %xmm0         /* a  = A[i][j]        */
        vmulsd  (%rdx,%r10,8), %xmm0, %xmm1 /* a * p[j]            */
        vaddsd  %xmm5, %xmm1, %xmm5
        vmulsd  %xmm4, %xmm0, %xmm1         /* r[i] * a            */
        vaddsd  (%rcx,%r10,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx,%r10,8)        /* s[j] = ...          */
        incq    %r10
        cmpq    %r10, %r11
        jg      .Lpre

.Lvec:
        cmpq    %rax, %r10
        jge     .Lsum                   /* m < 8: nothing left     */
.Lvec_loop:
        /* columns j .. j+3 */
        vmovupd (%r9,%r10,8), %ymm0
        vmulpd  (%rdx,%r10,8), %ymm0, %ymm1
        vaddpd  %ymm5, %ymm1, %ymm5
        vmulpd  %ymm4, %ymm0, %ymm1
        vaddpd  (%rcx,%r10,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rcx,%r10,8)

        /* columns j+4 .. j+7 */
        vmovupd 32(%r9,%r10,8), %ymm0
        vmulpd  32(%rdx,%r10,8), %ymm0, %ymm1
        vaddpd  %ymm6, %ymm1, %ymm6
        vmulpd  %ymm4, %ymm0, %ymm1
        vaddpd  32(%rcx,%r10,8), %ymm1, %ymm1
        vmovupd %ymm1, 32(%rcx,%r10,8)

        addq    $8, %r10
        cmpq    %rax, %r10
        jl      .Lvec_loop

.Lsum:
        /* horizontal sum of the dot accumulators -> q[i] */
        vaddpd  %ymm6, %ymm5, %ymm5
        vextractf128 $1, %ymm5, %xmm1
        vaddpd  %xmm1, %xmm5, %xmm5
        vunpckhpd %xmm5, %xmm5, %xmm1
        vaddsd  %xmm1, %xmm5, %xmm5
        vmovsd  %xmm5, (%r8)

        addq    $8, %r8                 /* next q[i]  */
        addq    $8, %rdi                /* next r[i]  */
        leaq    (%r9,%rax,8), %r9       /* next row of A */
        decq    %rsi
        jnz     .Lrow

        vzeroupper
        ret

        .cfi_endproc
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
