/* spark_flattening.s -- x86-64, SSE2, System V AMD64 ABI
 *
 * void spark_flattening(long n, const double *q, double *flat);
 *
 * Register map inside the loop:
 *   rdi = unused after setup
 *   rsi = q (kept)
 *   rdx = &flat[i]
 *   r8  = &cell i, field 0   (= q + 168 + 56*i)
 *   rcx = remaining cell count
 *
 *   xmm8  = 0.85
 *   xmm9  = 0.85 - 0.75           (exact double subtraction)
 *   xmm10 = 1.0
 *   xmm11 = 0.0
 *   xmm12 = 0x7fffffffffffffff    (abs mask)
 *   xmm13 = 0.75
 *   xmm14 = 2.0   ( == 1/(0.75-0.25) ; division by 0.5 is exactly x*2 )
 *   xmm15 = running minimum m
 *
 *   xmm0..xmm7 are scratches.
 *
 * Cell c, field v lives at q + 56*c + 168 + 8*v ; field 1 = u, 4 = p, 5 = gamma.
 * All addresses are addressed from r8, where r8 corresponds to cell i.
 */

        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        /* rdi = n, rsi = q, rdx = flat */
        testq   %rdi, %rdi
        jle     .Ldone

        /* ----- constants -------------------------------------------- */
        movsd   .LC85(%rip),  %xmm8          /* 0.85                      */
        movapd  %xmm8, %xmm9
        subsd   .LC75(%rip),  %xmm9          /* 0.85-0.75 (as in C)       */
        movsd   .LC1(%rip),   %xmm10         /* 1.0                       */
        pxor    %xmm11, %xmm11               /* 0.0                       */
        movsd   .LCABS(%rip), %xmm12         /* abs mask                  */
        movsd   .LC75(%rip),  %xmm13         /* 0.75                      */
        movsd   .LC2(%rip),   %xmm14         /* 2.0 == 1/(0.75-0.25)      */

        leaq    168(%rsi), %r8               /* &cell 0 , field 0         */
        movq    %rdi, %rcx
        .p2align 4

.Lloop:
        movapd  %xmm10, %xmm15               /* m = 1                     */

        /* ================= j = i-1 ================================ */
        /* p[j+1]=p[i], p[j-1]=p[i-2], p[j+2]=p[i+1], p[j-2]=p[i-3]    */
        movsd   32(%r8),  %xmm0              /* p[i]                      */
        subsd   -80(%r8), %xmm0              /* p[i] - p[i-2]             */
        andpd   %xmm12,   %xmm0              /* d1 = | ... |              */
        movsd   88(%r8),  %xmm1              /* p[i+1]                    */
        subsd   -136(%r8),%xmm1              /* p[i+1] - p[i-3]           */
        andpd   %xmm12,   %xmm1              /* d2                        */
        maxsd   .LCE99(%rip), %xmm1          /* max(d2, 1e-99)            */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                 /* beta                      */
        movsd   -16(%r8), %xmm3              /* gamma[i-1]                */
        mulsd   -24(%r8), %xmm3              /* gamma[i-1] * p[i-1]       */
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4                 /* z = d1/(gamma*p)          */
        movapd  %xmm8, %xmm5
        subsd   %xmm2, %xmm5                 /* 0.85 - beta               */
        divsd   %xmm9, %xmm5                 /* / (0.85-0.75)             */
        minsd   %xmm10, %xmm5
        maxsd   %xmm11, %xmm5                /* f = clamp01(...)          */
        movapd  %xmm13, %xmm6
        subsd   %xmm4, %xmm6                 /* 0.75 - z                  */
        mulsd   %xmm14, %xmm6                /* / (0.75-0.25)             */
        minsd   %xmm10, %xmm6
        maxsd   %xmm11, %xmm6                /* g = clamp01(...)          */
        maxsd   %xmm6, %xmm5                 /* f = max(f, g)             */
        movsd   8(%r8),   %xmm7              /* u[j+1] = u[i]             */
        cmpsd   $1, -104(%r8), %xmm7         /* mask = u[i] < u[i-2]      */
        movapd  %xmm5, %xmm2                 /* ret = f2 ?
                                                 (else branch: 1.0)       */
        andpd   %xmm7, %xmm2                 /* f2  when cond             */
        movapd  %xmm7, %xmm3
        andnpd  %xmm10, %xmm3                /* 1.0 when !cond            */
        orpd    %xmm3, %xmm2
        minsd   %xmm2, %xmm15                /* m = min(m, ret)           */

        /* ================= j = i ================================== */
        /* p[j+1]=p[i+1], p[j-1]=p[i-1], p[j+2]=p[i+2], p[j-2]=p[i-2]  */
        movsd   88(%r8),   %xmm0             /* p[i+1]                    */
        subsd   -24(%r8),  %xmm0             /* p[i+1] - p[i-1]           */
        andpd   %xmm12,    %xmm0             /* d1                        */
        movsd   144(%r8),  %xmm1             /* p[i+2]                    */
        subsd   -80(%r8),  %xmm1             /* p[i+2] - p[i-2]           */
        andpd   %xmm12,    %xmm1             /* d2                        */
        maxsd   .LCE99(%rip), %xmm1          /* max(d2, 1e-99)            */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                 /* beta                      */
        movsd   40(%r8),   %xmm3             /* gamma[i]                  */
        mulsd   32(%r8),   %xmm3             /* gamma[i] * p[i]           */
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4                 /* z                         */
        movapd  %xmm8, %xmm5
        subsd   %xmm2, %xmm5                 /* 0.85 - beta               */
        divsd   %xmm9, %xmm5                 /* / (0.85-0.75)             */
        minsd   %xmm10, %xmm5
        maxsd   %xmm11, %xmm5                /* f                         */
        movapd  %xmm13, %xmm6
        subsd   %xmm4, %xmm6                 /* 0.75 - z                  */
        mulsd   %xmm14, %xmm6                /* / (0.75-0.25)             */
        minsd   %xmm10, %xmm6
        maxsd   %xmm11, %xmm6                /* g                         */
        maxsd   %xmm6, %xmm5                 /* f = max(f, g)             */
        movsd   64(%r8),   %xmm7             /* u[j+1] = u[i+1]           */
        cmpsd   $1, -48(%r8), %xmm7          /* mask = u[i+1] < u[i-1]    */
        movapd  %xmm5, %xmm2
        andpd   %xmm7, %xmm2
        movapd  %xmm7, %xmm3
        andnpd  %xmm10, %xmm3
        orpd    %xmm3, %xmm2
        minsd   %xmm2, %xmm15                /* m = min(m, ret)           */

        /* ================= j = i+1 ================================ */
        /* p[j+1]=p[i+2], p[j-1]=p[i],   p[j+2]=p[i+3], p[j-2]=p[i-1]  */
        movsd   144(%r8),  %xmm0             /* p[i+2]                    */
        subsd   32(%r8),   %xmm0             /* p[i+2] - p[i]             */
        andpd   %xmm12,    %xmm0             /* d1                        */
        movsd   200(%r8),  %xmm1             /* p[i+3]                    */
        subsd   -24(%r8),  %xmm1             /* p[i+3] - p[i-1]           */
        andpd   %xmm12,    %xmm1             /* d2                        */
        maxsd   .LCE99(%rip), %xmm1          /* max(d2, 1e-99)            */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                 /* beta                      */
        movsd   96(%r8),   %xmm3             /* gamma[i+1]                */
        mulsd   88(%r8),   %xmm3             /* gamma[i+1] * p[i+1]       */
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4                 /* z                         */
        movapd  %xmm8, %xmm5
        subsd   %xmm2, %xmm5                 /* 0.85 - beta               */
        divsd   %xmm9, %xmm5                 /* / (0.85-0.75)             */
        minsd   %xmm10, %xmm5
        maxsd   %xmm11, %xmm5                /* f                         */
        movapd  %xmm13, %xmm6
        subsd   %xmm4, %xmm6                 /* 0.75 - z                  */
        mulsd   %xmm14, %xmm6                /* / (0.75-0.25)             */
        minsd   %xmm10, %xmm6
        maxsd   %xmm11, %xmm6                /* g                         */
        maxsd   %xmm6, %xmm5                 /* f = max(f, g)             */
        movsd   120(%r8),  %xmm7             /* u[j+1] = u[i+2]           */
        cmpsd   $1, 8(%r8), %xmm7            /* mask = u[i+2] < u[i]      */
        movapd  %xmm5, %xmm2
        andpd   %xmm7, %xmm2
        movapd  %xmm7, %xmm3
        andnpd  %xmm10, %xmm3
        orpd    %xmm3, %xmm2
        minsd   %xmm2, %xmm15                /* m = min(m, ret)           */

        /* -------- store and advance -------------------------------- */
        movsd   %xmm15, (%rdx)               /* flat[i] = m               */
        addq    $8,   %rdx
        addq    $56,  %r8
        decq    %rcx
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .align 8
.LC85:  .double 0.85
.LC75:  .double 0.75
.LC1:   .double 1.0
.LC2:   .double 2.0
.LCE99: .double 1e-99
.LCABS: .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
