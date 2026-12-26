    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

/* ------------------------------------------------------------------
 * CALC_F : computes f(j) for the cell pointed to by %rcx
 *          (%rcx = q + 56*(j+3), i.e. &density of cell j)
 *
 *   result : %xmm3
 *   clobbers: %xmm0, %xmm1, %xmm2, %xmm3, %xmm4
 *
 *   constants: xmm8=|mask| xmm9=1.0 xmm10=1e-99 xmm11=0.85
 *              xmm12=(0.85-0.75) xmm13=0.75 xmm14=2.0 xmm15=0.0
 * ------------------------------------------------------------------ */
    .macro CALC_F
    movsd   88(%rcx), %xmm0          /* p[j+1]                       */
    subsd   -24(%rcx), %xmm0         /* p[j+1] - p[j-1]              */
    andpd   %xmm8, %xmm0             /* d1 = |.|                     */
    movsd   144(%rcx), %xmm1         /* p[j+2]                       */
    subsd   -80(%rcx), %xmm1         /* p[j+2] - p[j-2]              */
    andpd   %xmm8, %xmm1             /* d2 = |.|                     */
    maxsd   %xmm10, %xmm1            /* max(d2, 1e-99)               */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2             /* beta                         */
    movapd  %xmm11, %xmm3
    subsd   %xmm2, %xmm3             /* 0.85 - beta                  */
    divsd   %xmm12, %xmm3            /* / (0.85 - 0.75)              */
    minsd   %xmm9, %xmm3             /* min(1, .)                    */
    maxsd   %xmm15, %xmm3            /* f = max(0, .)                */

    movsd   40(%rcx), %xmm4          /* gamma[j]                     */
    mulsd   32(%rcx), %xmm4          /* gamma[j]*p[j]                */
    divsd   %xmm4, %xmm0             /* z = d1 / (gamma*p)           */

    movapd  %xmm13, %xmm2
    subsd   %xmm0, %xmm2             /* 0.75 - z                     */
    mulsd   %xmm14, %xmm2            /* / (0.75-0.25)  == *2  (exact)*/
    minsd   %xmm9, %xmm2             /* min(1, .)                    */
    maxsd   %xmm2, %xmm3             /* f_if = max(f, .)             */

    movsd   64(%rcx), %xmm1          /* u[j+1]                       */
    cmpltsd -48(%rcx), %xmm1         /* mask = u[j+1] < u[j-1]       */
    andpd   %xmm1, %xmm3             /* select f_if ...              */
    andnpd  %xmm9, %xmm1             /* ... else 1.0                 */
    orpd    %xmm1, %xmm3
    .endm

/* ------------------------------------------------------------------
 * void spark_flattening(long n, const double *q, double *flat)
 *      rdi = n, rsi = q, rdx = flat
 * ------------------------------------------------------------------ */
spark_flattening:
    movapd  .LCabs(%rip),  %xmm8
    movsd   .LCone(%rip),  %xmm9
    movsd   .LCtiny(%rip), %xmm10
    movsd   .LC085(%rip),  %xmm11
    movsd   .LCden(%rip),  %xmm12
    movsd   .LC075(%rip),  %xmm13
    movsd   .LCtwo(%rip),  %xmm14
    xorpd   %xmm15, %xmm15

    /* cell -1 : q + 56*(-1+3) = q + 112 */
    leaq    112(%rsi), %rcx

    CALC_F                          /* f(-1) */
    movapd  %xmm3, %xmm5

    addq    $56, %rcx
    CALC_F                          /* f(0)  */
    movapd  %xmm3, %xmm6

    xorl    %eax, %eax              /* i = 0 */

.Lloop:
    addq    $56, %rcx               /* cell i+1 */
    CALC_F                          /* f(i+1) */

    movapd  %xmm5, %xmm0            /* f(i-1) */
    minsd   %xmm6, %xmm0            /* min with f(i)   */
    minsd   %xmm3, %xmm0            /* min with f(i+1) */
    movsd   %xmm0, (%rdx,%rax,8)

    movapd  %xmm6, %xmm5            /* roll the window */
    movapd  %xmm3, %xmm6

    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop

    ret
    .size   spark_flattening, .-spark_flattening

/* ------------------------------------------------------------------ */
    .section .rodata
    .align  16
.LCabs:  .quad 0x7fffffffffffffff
         .quad 0x7fffffffffffffff
.LCone:  .quad 0x3ff0000000000000      /* 1.0                        */
.LC085:  .quad 0x3feb333333333333      /* 0.85                       */
.LCden:  .quad 0x3fb9999999999998      /* exact 0.85 - 0.75          */
.LC075:  .quad 0x3fe8000000000000      /* 0.75                       */
.LCtwo:  .quad 0x4000000000000000      /* 2.0 == 1/(0.75-0.25)       */
.LCtiny: .double 1e-99
    .section .note.GNU-stack,"",@progbits
