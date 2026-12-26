/*
 * ni_flattening.s — x86-64, System V AMD64 ABI, GNU assembler, AT&T syntax.
 *
 *   void ni_flattening(long n, const double *q, double *flat);
 *
 *   rdi = n        (runtime value, >= 1)
 *   rsi = q        (n+4 cells, cells -2 .. n+1, 7 doubles per cell)
 *   rdx = flat     (n output doubles, flat[i] for cell i)
 *
 * Cell layout:  Q(i, v) = q[7*(i+2) + v],  v = DENS(0), VELX(1), VELY(2),
 *               VELZ(3), PRES(4), GAMC(5), RHOE(6)
 *
 * rax = &Q(0,0) = q + 112 bytes advances by one cell (56 bytes) per
 * iteration.  Fixed displacements from the base of cell i:
 *
 *      Q(i-2, PRES) : -80        Q(i-1, PRES) : -24
 *      Q(i,   VELX) :   8        Q(i,   PRES) :  32
 *      Q(i,   GAMC) :  40        Q(i+1, VELX) :  64
 *      Q(i+1, PRES) :  88        Q(i+2, PRES) : 144
 *
 * The C conditional expressions map onto SSE2 min/max exactly as follows
 * (including NaN and signed-zero behaviour):
 *
 *      x < 1.0 ? x : 1.0   ->  minsd  (dst = x,  src = 1.0)
 *      x > 0.0 ? x : 0.0   ->  maxsd  (dst = x,  src = 0.0)
 *      a > fz  ? a : fz    ->  maxsd  (dst = a,  src = fz)
 *
 * The velocity test uses comisd + jae/jp, so unordered (NaN) operands make
 * the "<" comparison false exactly like C does.
 * Only SSE2 is used; no calls; no alignment or size assumptions.
 */

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone                      /* n <= 0: nothing to do            */

        leaq    112(%rsi), %rax             /* rax = &Q(0,0) = q + 112 bytes    */

        /* constants (caller-saved XMM registers)                            */
        movsd   .Lc_abs(%rip),  %xmm7       /* 0x7fffffffffffffff  |x| mask     */
        movsd   .Lc_eps(%rip),  %xmm8       /* 1e-99                              */
        movsd   .Lc_085(%rip),  %xmm9       /* 0.85                               */
        movsd   .Lc_010(%rip),  %xmm10      /* 0.10                               */
        movsd   .Lc_one(%rip),  %xmm11      /* 1.0                                */
        movsd   .Lc_075(%rip),  %xmm12      /* 0.75                               */
        movsd   .Lc_050(%rip),  %xmm13      /* 0.50                               */
        movsd   .Lc_zero(%rip), %xmm14      /* 0.0                                */

        .p2align 4
.Lloop:
        /* dp  = |Q(i+1,PRES) - Q(i-1,PRES)|                                 */
        movsd    88(%rax), %xmm0            /* Q(i+1, PRES)                     */
        subsd   -24(%rax), %xmm0            /* dp  (signed)                     */
        andpd   %xmm7, %xmm0                /* |dp|                             */

        /* dp2 = |Q(i+2,PRES) - Q(i-2,PRES)|                                 */
        movsd   144(%rax), %xmm1            /* Q(i+2, PRES)                     */
        subsd   -80(%rax), %xmm1            /* dp2 (signed)                     */
        andpd   %xmm7, %xmm1                /* |dp2|                            */

        /* b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)                              */
        movapd  %xmm1, %xmm2
        maxsd   %xmm8, %xmm2                /* denom = max(dp2, 1e-99)          */
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3                /* xmm3 = b                         */

        /* z = dp / (Q(i,GAMC) * Q(i,PRES))                                  */
        movsd    40(%rax), %xmm2            /* Q(i, GAMC)                       */
        mulsd    32(%rax), %xmm2            /* gamma * pressure                 */
        movapd  %xmm0, %xmm4
        divsd   %xmm2, %xmm4                /* xmm4 = z                         */

        /* a = clamp01((0.85 - b) / 0.10)                                    */
        movapd  %xmm9, %xmm5                /* 0.85                             */
        subsd   %xmm3, %xmm5                /* 0.85 - b                         */
        divsd   %xmm10, %xmm5               /* / 0.10                           */
        minsd   %xmm11, %xmm5               /* a = min(a, 1.0)                  */
        maxsd   %xmm14, %xmm5               /* a = max(a, 0.0)   -> xmm5 = a    */

        /* f = 1.0  (default)                                                */
        movapd  %xmm11, %xmm6

        /* if (Q(i+1,VELX) < Q(i,VELX)) { ... }                              */
        movsd    64(%rax), %xmm2            /* Q(i+1, VELX)                     */
        comisd   8(%rax), %xmm2             /* compare with Q(i, VELX)          */
        jae     .Lstore                     /* not less          -> f = 1.0     */
        jp      .Lstore                     /* unordered (NaN)   -> f = 1.0     */

        /* fz = (0.75 - z) / 0.50;  fz = fz < 1.0 ? fz : 1.0                  */
        movapd  %xmm12, %xmm2               /* 0.75                             */
        subsd   %xmm4, %xmm2                /* 0.75 - z                         */
        divsd   %xmm13, %xmm2               /* / 0.50                           */
        minsd   %xmm11, %xmm2               /* fz = min(fz, 1.0)                */

        /* f = (a > fz) ? a : fz                                             */
        movapd  %xmm5, %xmm6                /* f = a                            */
        maxsd   %xmm2, %xmm6                /* f = max(a, fz)                   */

.Lstore:
        /* flat[i] = f < 1.0 ? f : 1.0                                       */
        minsd   %xmm11, %xmm6               /* min(f, 1.0)                      */
        movsd   %xmm6, (%rdx)

        addq    $56, %rax                   /* next cell                        */
        addq    $8, %rdx                    /* next output slot                 */
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening


        .section .rodata
        .p2align 3
.Lc_abs:   .quad   0x7fffffffffffffff
.Lc_eps:   .double 1.0e-99
.Lc_085:   .double 0.85
.Lc_010:   .double 0.10
.Lc_one:   .double 1.0
.Lc_075:   .double 0.75
.Lc_050:   .double 0.50
.Lc_zero:  .double 0.0

        .section .note.GNU-stack,"",@progbits
