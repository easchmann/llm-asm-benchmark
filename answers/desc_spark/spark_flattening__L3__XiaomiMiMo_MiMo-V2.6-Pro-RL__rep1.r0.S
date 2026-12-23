/*
 * void spark_flattening(long n, const double *q, double *flat);
 *
 * n    : number of real cells (cells are numbered -3 .. n+2 in q)
 * q    : (n+6) cells * 7 doubles  {rho, vx, vy, vz, P, gamma, e}
 *        value v of cell i  ->  q[7*(i+3)+v]
 * flat : n output doubles, flat[i] for cell i
 *
 * System V ABI: n -> %rdi, q -> %rsi, flat -> %rdx
 */

        .text

/*
 * Computes the flattening coefficient of cell j.
 *   %r10 must hold B = q + 56*(j+3)  (address of the density of cell j)
 *   result is left in %xmm3
 *   clobbers %xmm0..%xmm6
 *
 * Offsets from B (B = address of cell j):
 *   P[j-2] : -80   P[j-1] : -24   P[j] : 32   P[j+1] : 88   P[j+2] : 144
 *   vx[j-1]: -48   vx[j+1]:  64   gamma[j]: 40
 */
        .macro  compute_value
        movsd    88(%r10), %xmm2        /* P[j+1] */
        subsd   -24(%r10), %xmm2        /* - P[j-1] */
        andpd   .LC_abs(%rip), %xmm2    /* d = |P[j+1]-P[j-1]| */

        movsd   144(%r10), %xmm1        /* P[j+2] */
        subsd   -80(%r10), %xmm1        /* - P[j-2] */
        andpd   .LC_abs(%rip), %xmm1    /* |P[j+2]-P[j-2]| */
        maxsd   .LC_eps(%rip), %xmm1    /* den = max(..., 1e-99) */

        movapd   %xmm2, %xmm0
        divsd    %xmm1, %xmm0           /* beta = d/den */

        movsd   40(%r10), %xmm1         /* gamma[j] */
        mulsd   32(%r10), %xmm1         /* gamma[j] * P[j] */
        movapd   %xmm2, %xmm3
        divsd    %xmm1, %xmm3           /* z = d/(gamma[j]*P[j]) */

        /* v1 = clamp((0.85 - beta)/(0.85-0.75), 0, 1) */
        movsd   .LC_085(%rip), %xmm4
        subsd   %xmm0, %xmm4            /* 0.85 - beta */
        divsd   .LC_del1(%rip), %xmm4   /* / (0.85 - 0.75) */
        minsd   .LC_one(%rip), %xmm4    /* at most 1  */
        maxsd   .LC_zero(%rip), %xmm4   /* at least 0 */

        /* v2 = min((0.75 - z)/(0.75-0.25), 1) */
        movsd   .LC_075(%rip), %xmm5
        subsd   %xmm3, %xmm5            /* 0.75 - z */
        addsd   %xmm5, %xmm5            /* divide by (0.75-0.25) == 0.5 */
        minsd   .LC_one(%rip), %xmm5    /* at most 1 */

        maxsd   %xmm5, %xmm4            /* max(v1, v2) */

        /* condition: vx[j+1] < vx[j-1] */
        movsd    64(%r10), %xmm2        /* vx[j+1] */
        cmpltsd -48(%r10), %xmm2        /* mask: all ones if vx[j+1] < vx[j-1] */
        pcmpeqd  %xmm3, %xmm3           /* all ones */
        xorpd    %xmm2, %xmm3           /* ~mask */
        movsd    .LC_one(%rip), %xmm6   /* 1.0 */
        andpd    %xmm6, %xmm3           /* (!cond) ? 1.0 : 0 */
        andpd    %xmm2, %xmm4           /* (cond)  ? max(v1,v2) : 0 */
        orpd     %xmm4, %xmm3           /* value of cell j -> %xmm3 */
        .endm


        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        /* %rdi = n, %rsi = q, %rdx = flat  */

        leaq    112(%rsi), %r10         /* B for cell j = -1  (q + 56*2) */
        movq    %rdi, %r11              /* loop count = n */

        compute_value                   /* val(-1) */
        movapd  %xmm3, %xmm7            /* a = val(-1) */
        addq    $56, %r10

        compute_value                   /* val(0) */
        movapd  %xmm3, %xmm8            /* b = val(0) */
        addq    $56, %r10               /* -> B of cell 1 */

        testq   %r11, %r11
        jle     .Ldone

        .p2align 4
.Lloop:
        /* j = 1 .. n ; a = val(j-2), b = val(j-1) */
        compute_value                   /* c = val(j) in %xmm3 */

        movapd  %xmm7, %xmm9
        minsd   %xmm8, %xmm9            /* min(val(j-2), val(j-1)) */
        minsd   %xmm3, %xmm9            /* min of the three */
        movsd   %xmm9, (%rdx)           /* flat[j-1] */
        addq    $8, %rdx

        movapd  %xmm8, %xmm7            /* a = val(j-1) */
        movapd  %xmm3, %xmm8            /* b = val(j)   */
        addq    $56, %r10
        decq    %r11
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening


        .section .rodata
        .p2align 4
.LC_abs:                                /* sign bit mask for doubles */
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LC_eps:        .double 1e-99           /* lower bound for beta's denominator */
.LC_one:        .double 1.0
.LC_zero:       .double 0.0
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_del1:       .quad   0x3fb9999999999998   /* (0.85 - 0.75) as C folds it */
