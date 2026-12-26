/* spark_shockdetect(long n, const double *q, double tiny, long *shock)
 * System V AMD64: rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Scalar SSE2 implementation. MINSD/MAXSD operand order is chosen so that
 * the NaN and equal-value behaviour matches the C ternaries exactly.
 *
 * Register use:
 *   rdi  n
 *   rsi  q (base)
 *   rdx  shock (advances 8 bytes per cell)
 *   r8   loop index i
 *   r10  pointer to Q(i-1, 0) = q + 56*i (advances 56 bytes per cell)
 *   r9, rax  scratch for the final flags/result
 *   xmm0 tiny (preserved)
 *   xmm2 minp, xmm3 minc
 *   xmm4..xmm7 scratch
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function

/* CELL off: fold cell (i-1 + k) into minp (xmm2) and minc (xmm3).
 * Cell base is r10 + off, with off = 0, 56, 112 for k = 0, 1, 2.
 *   DENS = 0, VELX = 8, PRES = 32, GAMC = 40 (byte offsets)
 */
        .macro CELL off
        movsd   \off+40(%r10), %xmm4    /* gamma                          */
        mulsd   \off+32(%r10), %xmm4    /* gamma * pres                   */
        movsd   \off+0(%r10), %xmm5     /* dens                           */
        maxsd   %xmm0, %xmm5            /* xmm5 = dens > tiny ? dens : tiny */
        divsd   %xmm5, %xmm4            /* gamma*pres / max(dens,tiny)    */
        sqrtsd  %xmm4, %xmm4            /* sound speed c                  */
        minsd   %xmm4, %xmm3            /* minc = minc < c ? minc : c     */
        movsd   \off+32(%r10), %xmm6    /* pres                           */
        minsd   %xmm6, %xmm2            /* minp = minp < p ? minp : p     */
        .endm

spark_shockdetect:
        test    %rdi, %rdi
        jle     .Ldone

        xorl    %r8d, %r8d              /* i = 0 */
        movq    %rsi, %r10              /* Q(-1,0) = q[0] */

.Lloop:
        movsd   .Lbigmax(%rip), %xmm2   /* minp = DBL_MAX */
        movsd   .Lbigmax(%rip), %xmm3   /* minc = DBL_MAX */

        CELL    0                       /* ii = i-1 */
        CELL    56                      /* ii = i   */
        CELL    112                     /* ii = i+1 */

        /* divv = 0.5 * (Q(i+1,VELX) - Q(i-1,VELX)) */
        movsd   120(%r10), %xmm5        /* Q(i+1,VELX) */
        subsd   8(%r10), %xmm5          /* - Q(i-1,VELX) */
        mulsd   .Lhalf(%rip), %xmm5

        /* gradp = |0.5 * (Q(i+1,PRES) - Q(i-1,PRES))| */
        movsd   144(%r10), %xmm4        /* Q(i+1,PRES) */
        subsd   32(%r10), %xmm4         /* - Q(i-1,PRES) */
        mulsd   .Lhalf(%rip), %xmm4
        andpd   .Labsmask(%rip), %xmm4

        /* h = 0.5 * minp */
        mulsd   .Lhalf(%rip), %xmm2

        /* negt = -(0.1 * minc) */
        movsd   .Ltenth(%rip), %xmm7
        mulsd   %xmm3, %xmm7
        xorpd   .Lsignmask(%rip), %xmm7

        /* cond1: gradp >= h  (false if unordered) */
        ucomisd %xmm2, %xmm4
        setae   %r9b

        /* cond2: negt >= divv  (false if unordered) */
        ucomisd %xmm5, %xmm7
        setae   %al

        andb    %r9b, %al
        movzbq  %al, %rax
        movq    %rax, (%rdx)            /* shock[i] = cond1 && cond2 */

        addq    $56, %r10
        addq    $8, %rdx
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Lloop

.Ldone:
        ret

        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .balign 16
.Labsmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask:
        .quad   0x8000000000000000, 0x8000000000000000
.Lhalf:
        .double 0.5
.Ltenth:
        .double 0.1
.Lbigmax:
        .double 1.7976931348623157e308  /* DBL_MAX */

        .section .note.GNU-stack, "", @progbits
