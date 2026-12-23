/* ni_flattening(long n, const double *q, double *flat)
 *
 * System V AMD64 ABI:  rdi = n, rsi = q, rdx = flat
 *
 * Memory layout of q:
 *   cells are numbered -2 .. n+1, cell i starts at q + 56*(i+2) bytes
 *   (7 doubles per cell): [rho, ux, uy, uz, p, gamma, e]
 *   offsets inside a cell block:  0, 8, 16, 24, 32, 40, 48
 *
 * Per cell i (0 <= i < n), with B = &(cell i block):
 *   d   = |p[i+1] - p[i-1]|            ( 88(B), -24(B) )
 *   e   = |p[i+2] - p[i-2]|            ( 144(B), -80(B) )
 *   b   = d / max(e, 1e-99)
 *   z   = d / (gamma[i] * p[i])        ( 40(B), 32(B) )
 *   t1  = clamp((0.85 - b)/0.10, 0, 1)
 *   t2  = min((0.75 - z)/0.50, 1)
 *   flat[i] = (ux[i+1] < ux[i]) ? min(max(t1,t2),1) : 1
 *
 * Uses SSE2 only.  No external calls.
 */

        .section .rodata

        .p2align 4
.Lc_abs:        .quad   0x7fffffffffffffff      /* sign bit clear mask  */
                .quad   0x0000000000000000

        .p2align 3
.Lc_eps:        .double 1e-99
.Lc_085:        .double 0.85
.Lc_010:        .double 0.10
.Lc_075:        .double 0.75
.Lc_050:        .double 0.50
.Lc_one:        .double 1.0

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
        .p2align 4
ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        /* Materialise the constants once. */
        movapd  .Lc_abs(%rip), %xmm8            /* absolute-value mask   */
        movsd   .Lc_eps(%rip), %xmm9            /* 1e-99                 */
        movsd   .Lc_085(%rip), %xmm10           /* 0.85                  */
        movsd   .Lc_010(%rip), %xmm11           /* 0.10                  */
        movsd   .Lc_075(%rip), %xmm12           /* 0.75                  */
        movsd   .Lc_050(%rip), %xmm13           /* 0.50                  */
        xorpd   %xmm14, %xmm14                  /* 0.0                   */
        movsd   .Lc_one(%rip), %xmm15           /* 1.0                   */

        /* r8  -> base of cell i (i = 0 initially),  rdx -> flat[i].      */
        leaq    112(%rsi), %r8                  /* q + 56*(0+2)          */

        .p2align 4
.Lloop:
        /* d = |p[i+1] - p[i-1]| */
        movsd   88(%r8), %xmm0                  /* p[i+1]                */
        subsd   -24(%r8), %xmm0                 /* p[i+1] - p[i-1]       */

        /* e = |p[i+2] - p[i-2]| */
        movsd   144(%r8), %xmm1                 /* p[i+2]                */
        subsd   -80(%r8), %xmm1                 /* p[i+2] - p[i-2]       */

        andpd   %xmm8, %xmm0                    /* d = |d|               */
        andpd   %xmm8, %xmm1                    /* e = |e|               */
        maxsd   %xmm9, %xmm1                    /* r = max(e, 1e-99)     */

        movaps  %xmm0, %xmm2                    /* d                     */
        divsd   %xmm1, %xmm2                    /* b = d / r             */

        /* z = d / (gamma[i] * p[i]) */
        movsd   32(%r8), %xmm3                  /* p[i]                  */
        mulsd   40(%r8), %xmm3                  /* gamma[i] * p[i]       */
        divsd   %xmm3, %xmm0                    /* z = d / (gamma*p)     */

        /* ux[i+1] < ux[i] ? */
        movsd   64(%r8), %xmm4                  /* ux[i+1]               */
        ucomisd 8(%r8), %xmm4                   /* vs ux[i]              */
        jae     .Lone                           /* not smaller -> flat=1 */

        /* t1 = clamp((0.85 - b) / 0.10, 0, 1) */
        movaps  %xmm10, %xmm4
        subsd   %xmm2, %xmm4                    /* 0.85 - b              */
        divsd   %xmm11, %xmm4                   /* / 0.10                */
        maxsd   %xmm14, %xmm4                   /* >= 0                  */
        minsd   %xmm15, %xmm4                   /* <= 1                  */

        /* t2 = min((0.75 - z) / 0.50, 1) */
        movaps  %xmm12, %xmm5
        subsd   %xmm0, %xmm5                    /* 0.75 - z              */
        divsd   %xmm13, %xmm5                   /* / 0.50                */
        minsd   %xmm15, %xmm5                   /* <= 1                  */

        /* flat[i] = min(max(t1, t2), 1) */
        maxsd   %xmm5, %xmm4
        minsd   %xmm15, %xmm4
        movsd   %xmm4, (%rdx)
        jmp     .Ladvance

        .p2align 4
.Lone:
        movsd   %xmm15, (%rdx)                  /* flat[i] = 1           */

.Ladvance:
        addq    $56, %r8                        /* next cell block       */
        addq    $8, %rdx                        /* next flat element     */
        decq    %rdi
        jne     .Lloop

.Ldone:
        ret

        .size   ni_flattening, .-ni_flattening

        .section .note.GNU-stack,"",@progbits
